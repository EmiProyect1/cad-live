# Menú, panel (HtmlDialog) y arranque de la sincronización.
require 'sketchup.rb'
require 'json'
require 'securerandom'
require 'set'
require_relative 'logic'
require_relative 'model_sync'
require_relative 'overlay'

module CadLive
  DICT = 'cad_live'.freeze

  # Un id por sesión de SketchUp: dos ventanas en la misma PC son dos personas distintas.
  def self.client_id
    @client_id ||= SecureRandom.uuid
  end

  def self.syncable?(e)
    e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
  end

  # Da un GUID a cada grupo o componente del nivel superior y corrige duplicados.
  def self.prepare_model
    model = Sketchup.active_model
    seen = Set.new
    count = 0
    model.start_operation('cad-live: preparar', true)
    model.entities.each do |e|
      next unless syncable?(e)
      guid = e.get_attribute(DICT, 'guid')
      if guid.nil? || seen.include?(guid)
        guid = SecureRandom.uuid
        e.set_attribute(DICT, 'guid', guid)
        count += 1
      end
      seen << guid
    end
    model.commit_operation
    UI.messagebox("#{count} GUID asignados.\nGuarda el archivo y copia este mismo .skp a las demás PCs antes de conectar.")
  end

  def self.send_to_server(obj)
    @dialog.execute_script("cadLive.send(#{obj.to_json})") if @dialog&.visible?
  end

  def self.panel_synced(count)
    @dialog&.execute_script("cadLive.synced(#{Integer(count)})")
  end

  def self.open_panel
    return @dialog.bring_to_front if @dialog&.visible?

    @dialog = UI::HtmlDialog.new(
      dialog_title: 'cad-live', preferences_key: 'cad_live.panel',
      style: UI::HtmlDialog::STYLE_DIALOG, width: 320, height: 440
    )
    @dialog.set_file(File.join(__dir__, 'ui', 'panel.html'))
    @dialog.add_action_callback('ready') do |_ctx|
      settings = {
        clientId: client_id,
        url: Sketchup.read_default('cad_live', 'url', ''),
        name: Sketchup.read_default('cad_live', 'name', '')
      }
      @dialog.execute_script("cadLive.init(#{settings.to_json})")
    end
    @dialog.add_action_callback('save_settings') do |_ctx, url, name|
      Sketchup.write_default('cad_live', 'url', url)
      Sketchup.write_default('cad_live', 'name', name)
    end
    @dialog.add_action_callback('message') do |_ctx, json|
      @sync ||= ModelSync.new(Sketchup.active_model, method(:send_to_server), method(:panel_synced))
      @sync.on_message(json)
    end
    @dialog.add_action_callback('disconnected') { |_ctx| @sync&.on_disconnected }
    @dialog.set_on_closed { @sync&.detach }
    @dialog.show
  end

  unless file_loaded?(__FILE__)
    menu = UI.menu('Extensions').add_submenu('cad-live')
    menu.add_item('Preparar modelo compartido') { prepare_model }
    menu.add_item('Abrir panel') { open_panel }
    file_loaded(__FILE__)
  end
end
