# Sincroniza las transformaciones de los objetos con GUID y aplica los bloqueos.
# Regla única (Logic.reconcile): lo que no es tuyo vuelve al servidor; lo tuyo o libre se envía.
module CadLive
  class ModelSync
    OP_CHUNK = 100 # cambios por mensaje: ~350 bytes c/u, por debajo del límite de 64 KiB
    GUID_CHUNK = 1000

    def initialize(model, sender)
      @model = model
      @send = sender
      @index = {}       # guid -> entidad
      @server = {}      # guid -> transformación conocida del servidor (16 números)
      @owners = {}      # guid -> clientId que lo tiene bloqueado
      @last_from = {}   # guid -> clientId del último cambio aceptado
      @users = {}       # clientId -> { name:, color: } (no se borran, para nombrar bloqueos en gracia)
      @locked_by_us = Set.new
      @selected = Set.new
      @dirty = Set.new
      @undo_dirty = Set.new
      @scheduled = false
      @applying = false
      @me = nil
      @observers = nil
    end

    # --- mensajes del servidor ---

    def on_message(json)
      m = JSON.parse(json)
      case m['t']
      when 'welcome' then start(m)
      when 'users' then remember_users(m['users'])
      when 'lock.state' then set_owners(m['locks'])
      when 'op' then on_op(m)
      when 'reject' then apply_transforms(m['guids'].map { |g| [g, @server[g]] }.select { |_, t| t })
      when 'error' then puts "cad-live: el servidor rechazó un mensaje: #{m['error']}"
      end
    rescue StandardError => e
      puts "cad-live: error procesando #{json[0, 200]}: #{e.message}"
    end

    def on_disconnected
      @selected.clear # al reconectar se vuelven a pedir los bloqueos de la selección
    end

    def foreign_locks
      @owners.filter_map do |g, owner|
        e = @index[g]
        next if owner == @me || e.nil? || !e.valid?
        [e, @users[owner] || { name: '?', color: '#888888' }]
      end
    end

    # --- eventos de SketchUp (llamados por los observers) ---

    def entity_modified(e)
      return if @applying
      g = guid_of(e)
      return unless g
      @dirty << g
      schedule
    end

    def undo_or_redo
      @undo_dirty.merge(@index.keys)
      schedule
    end

    def selection_changed
      schedule
    end

    private

    def start(m)
      @me = m['you']['id']
      @index = {}
      @model.entities.each do |e|
        g = CadLive.syncable?(e) && e.get_attribute(DICT, 'guid')
        @index[g] = e if g
      end
      @server = @index.transform_values { |e| e.transformation.to_a }
      remember_users(m['users'])
      apply_transforms(m['objects'].map { |o| [o['guid'], o['transform']] })
      m['objects'].each { |o| @server[o['guid']] = o['transform'] }
      # Lo que ya no aparece en la lista completa de bloqueos queda libre.
      released = (@owners.keys - m['locks'].map { |l| l['guid'] }).map { |g| { 'guid' => g, 'owner' => nil } }
      set_owners(m['locks'] + released)
      attach_observers
      # Lo que sigue siendo mío en el servidor parte como seleccionado: si ya no lo está, el próximo flush lo suelta.
      @selected = Logic.owned_guids(m['locks'], @me)
      schedule
      puts "cad-live: conectado como #{@me}, #{@index.size} objetos sincronizados"
    end

    def remember_users(list)
      list.each { |u| @users[u['id']] = { name: u['name'], color: u['color'] } }
      @model.active_view.invalidate
    end

    def on_op(m)
      remote = []
      m['changes'].each do |c|
        @server[c['guid']] = c['transform']
        @last_from[c['guid']] = m['from']
        remote << [c['guid'], c['transform']] unless m['from'] == @me # el eco propio solo confirma
      end
      apply_transforms(remote)
    end

    def set_owners(locks)
      lock_changes = []
      deselect = []
      locks.each do |l|
        g = l['guid']
        owner = l['owner']
        owner ? @owners[g] = owner : @owners.delete(g)
        e = @index[g]
        next unless e&.valid?
        if owner && owner != @me
          deselect << e
          lock_changes << [e, true] if !e.locked? && @locked_by_us.add?(g)
        elsif @locked_by_us.delete?(g)
          lock_changes << [e, false]
        end
      end
      with_op('cad-live: bloqueo') { lock_changes.each { |e, v| e.locked = v } } unless lock_changes.empty?
      unless deselect.empty?
        @selected.subtract(deselect.map { |e| guid_of(e) })
        @model.selection.remove(deselect)
      end
      @model.active_view.invalidate
    end

    def apply_transforms(pairs)
      found = pairs.filter_map do |g, t|
        e = @index[g]
        next [e, t] if e&.valid?
        puts "cad-live: GUID desconocido #{g}, se ignora"
        nil
      end
      return if found.empty?
      with_op('cad-live: cambio remoto') do
        found.each do |e, t|
          was_locked = e.locked?
          e.locked = false if was_locked
          e.transformation = Geom::Transformation.new(t)
          e.locked = true if was_locked
        end
      end
      @model.active_view.invalidate
    end

    def with_op(name)
      @applying = true
      @model.start_operation(name, true)
      yield
      @model.commit_operation
    rescue StandardError
      @model.abort_operation
      raise
    ensure
      @applying = false
    end

    def guid_of(e)
      return nil unless e.valid? && CadLive.syncable?(e)
      g = e.get_attribute(DICT, 'guid')
      @index[g].equal?(e) ? g : nil # las copias pegadas comparten GUID: se ignoran en la fase 0
    end

    # Los observers no deben tocar el modelo: todo se difiere a un solo temporizador.
    def schedule
      return if @scheduled
      @scheduled = true
      UI.start_timer(0, false) do
        @scheduled = false
        flush
      end
    end

    def flush
      return unless @me
      flush_selection
      flush_changes
    end

    def flush_selection
      current = Set.new(@model.selection.filter_map { |e| guid_of(e) })
      added, removed = Logic.selection_diff(@selected, current)
      @selected = current
      added.each_slice(GUID_CHUNK) { |s| @send.call(t: 'lock.req', guids: s) }
      removed.each_slice(GUID_CHUNK) { |s| @send.call(t: 'lock.release', guids: s) }
    end

    def flush_changes
      dirty = @dirty | @undo_dirty
      undo = @undo_dirty
      @dirty = Set.new
      @undo_dirty = Set.new
      changes = []
      reverts = []
      dirty.each do |g|
        e = @index[g]
        next unless e&.valid?
        local = e.transformation.to_a
        owner = Logic.owner_for(lock_owner: @owners[g], last_writer: @last_from[g], undo: undo.include?(g))
        case Logic.reconcile(local: local, server: @server[g], owner: owner, me: @me)
        when :send then changes << { guid: g, transform: local }
        when :revert then reverts << [g, @server[g]]
        end
      end
      apply_transforms(reverts)
      relock_foreign(dirty)
      changes.each_slice(OP_CHUNK) { |s| @send.call(t: 'op', changes: s) }
    end

    # Si alguien desbloqueó a mano un objeto ajeno, se vuelve a bloquear.
    def relock_foreign(guids)
      todo = guids.filter_map do |g|
        e = @index[g]
        owner = @owners[g]
        [g, e] if owner && owner != @me && e&.valid? && !e.locked?
      end
      return if todo.empty?
      with_op('cad-live: bloqueo') do
        todo.each do |g, e|
          e.locked = true
          @locked_by_us << g
        end
      end
    end

    def attach_observers
      return if @observers
      @observers = [SelObserver.new(self), EntObserver.new(self), MdlObserver.new(self)]
      @model.selection.add_observer(@observers[0])
      @model.entities.add_observer(@observers[1])
      @model.add_observer(@observers[2])
      @model.overlays.add(LockOverlay.new(self))
    end
  end

  class SelObserver < Sketchup::SelectionObserver
    def initialize(sync)
      super()
      @sync = sync
    end

    def onSelectionBulkChange(_sel) = @sync.selection_changed
    def onSelectionCleared(_sel) = @sync.selection_changed
    def onSelectionAdded(_sel, _e) = @sync.selection_changed
    def onSelectionRemoved(_sel, _e) = @sync.selection_changed
  end

  class EntObserver < Sketchup::EntitiesObserver
    def initialize(sync)
      super()
      @sync = sync
    end

    def onElementModified(_entities, e) = @sync.entity_modified(e)
  end

  class MdlObserver < Sketchup::ModelObserver
    def initialize(sync)
      super()
      @sync = sync
    end

    def onTransactionUndo(_model) = @sync.undo_or_redo
    def onTransactionRedo(_model) = @sync.undo_or_redo
  end
end
