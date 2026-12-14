# Dibuja en la vista (sin tocar el modelo) un recuadro del color del dueño
# y su nombre sobre cada objeto bloqueado por otra persona. Requiere SketchUp 2023+.
module CadLive
  class LockOverlay < Sketchup::Overlay
    # Pares de esquinas de BoundingBox#corner que forman las 12 aristas.
    EDGES = (0..7).flat_map { |i| [1, 2, 4].map { |b| [i, i | b] } }.reject { |a, b| a == b }.freeze

    def initialize(sync)
      super('cad_live.locks', 'cad-live')
      @sync = sync
      self.enabled = true if respond_to?(:enabled=)
    end

    def getExtents
      Sketchup.active_model.bounds
    end

    def draw(view)
      @sync.foreign_locks.each do |e, user|
        color = Sketchup::Color.new(*user[:color].scan(/\h\h/).map { |h| h.to_i(16) })
        box = e.bounds
        view.line_width = 3
        view.drawing_color = color
        view.draw(GL_LINES, EDGES.flat_map { |a, b| [box.corner(a), box.corner(b)] })
        label_at = view.screen_coords(box.corner(6))
        view.draw_text(label_at, user[:name], color: color, size: 12, bold: true)
      end
    end
  end
end
