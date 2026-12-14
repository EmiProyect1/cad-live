# Utilidades de la prueba de punta a punta: dos SketchUp reales que se coordinan con archivos marca.
# Lo lanza sketchup/test/e2e/run.ps1; no se carga en uso normal.
require 'json'
load File.expand_path('../../cad_live.rb', __dir__) unless defined?(CadLive::ModelSync)

module CadLiveE2E
  OUT = File.join(__dir__, 'out')
  GUIDS = %w[
    11111111-1111-4111-8111-111111111111
    22222222-2222-4222-8222-222222222222
    33333333-3333-4333-8333-333333333333
  ].freeze
  STEP_TIMEOUT = 90

  class << self
    attr_accessor :role

    def log(msg)
      File.open(File.join(OUT, "#{role}.log"), 'a') { |f| f.puts("#{Time.now.strftime('%T.%L')} #{msg}") }
    end

    def check(name, cond) = log("#{cond ? 'PASS' : 'FAIL'} #{name}")
    def mark(name) = File.write(File.join(OUT, name), '')
    def marked?(name) = File.exist?(File.join(OUT, name))
    def model = Sketchup.active_model
    def sync = CadLive.instance_variable_get(:@sync)
    def connected? = sync&.instance_variable_get(:@me)
    def entity(i) = model.entities.find { |e| e.get_attribute('cad_live', 'guid') == GUIDS[i] }
    def origin(i) = entity(i).transformation.origin.to_a.map { |v| v.round(3) }

    # Condición que se cumple tras `seconds` desde que se empieza a evaluar.
    def pause(seconds)
      t = nil
      -> { (t ||= Time.now) && Time.now - t >= seconds }
    end

    def safe
      yield
    rescue StandardError => e
      log("ERROR #{e.class}: #{e.message} @ #{e.backtrace&.first}")
      nil
    end

    # Mismo modelo en las dos instancias: tres cubos con GUID fijo.
    def build_model
      GUIDS.each_with_index do |g, i|
        grp = model.entities.add_group
        grp.entities.add_face([0, 0, 0], [10, 0, 0], [10, 10, 0], [0, 10, 0]).pushpull(10)
        grp.transform!(Geom::Transformation.translation([i * 30, 0, 0]))
        grp.set_attribute('cad_live', 'guid', g)
      end
      # Como abrir un archivo de verdad: el modelo debe partir sin historial de Deshacer,
      # o Ctrl+Z llegaría a "crear los cubos".
      model.save
      base = File.join(OUT, "#{role}_base.skp")
      model.save_copy(base)
      Sketchup.open_file(base)
      log("modelo base: #{File.basename(model.path)}")
    end

    def connect(url, name)
      CadLive.open_panel
      dialog = CadLive.instance_variable_get(:@dialog)
      js = "document.getElementById('url').value=#{url.to_json};" \
           "document.getElementById('name').value=#{name.to_json};" \
           "document.getElementById('connect').click();"
      UI.start_timer(3, false) { safe { dialog.execute_script(js) } }
    end

    # Simula a la persona moviendo un objeto con la herramienta Mover.
    def user_move(i, vec)
      model.start_operation('Mover', true)
      entity(i).transform!(Geom::Transformation.translation(vec))
      model.commit_operation
    end

    # Pasos [etiqueta, condición, acción] en orden; uno a la vez, con tiempo límite.
    def run(steps)
      i = 0
      started = Time.now
      id = nil
      id = UI.start_timer(0.25, true) do
        if i >= steps.size
          UI.stop_timer(id)
          log('FIN')
          mark("#{role}_fin")
          next
        end
        label, cond, action = steps[i]
        if safe { cond.call }
          log("-- #{label}")
          safe { action.call }
          i += 1
          started = Time.now
        elsif Time.now - started > STEP_TIMEOUT
          UI.stop_timer(id)
          log("FAIL tiempo agotado: #{label}")
          mark("#{role}_fin")
        end
      end
    end
  end
end
