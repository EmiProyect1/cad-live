# cad-live: edición colaborativa en tiempo real para SketchUp. Licencia MIT.
require 'sketchup.rb'
require 'extensions.rb'

module CadLive
  unless file_loaded?(__FILE__)
    ext = SketchupExtension.new('cad-live', File.join(__dir__, 'cad_live', 'main'))
    ext.description = 'Edición colaborativa en tiempo real: cambios al instante y bloqueo por objeto.'
    ext.version = '0.0.1'
    ext.creator = 'cad-live'
    Sketchup.register_extension(ext, true)
    file_loaded(__FILE__)
  end
end
