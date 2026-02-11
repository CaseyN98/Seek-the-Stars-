require "gosu"
require "json"

module Platformer
  class Level
    TILE_SIZE = 32
    attr_reader :width, :height, :background, :victory_tile, :total_stars_initial

    def initialize(rows, background)
      @rows = rows.map(&:dup)
      @height = @rows.size
      @width = @rows.first.size
      @background = background
      @victory_tile = find_tile('V')
      @respawn_timers = {}
      @total_stars_initial = @rows.sum { |row| row.count('*') }
      load_sprites
    end

    def self.load(path)
      if path.end_with?(".json")
        load_tiled(path)
      else
        rows = File.readlines(path, chomp: true).reject { |line| line.strip.empty? }
        bg_line = rows.first&.start_with?("BG:") ? rows.shift : nil
        background = bg_line ? bg_line.split(":")[1].strip : nil
        new(rows, background)
      end
    end

    def self.load_tiled(path)
      data = JSON.parse(File.read(path))
      width, height = data["width"], data["height"]
      tile_w, tile_h = data["tilewidth"], data["tileheight"]

      rows = Array.new(height) { "." * width }
      background = nil

      # Your map uses ONE tileset: tiles.tsx
      firstgid = data["tilesets"][0]["firstgid"]

      data["layers"].each do |layer|
        case layer["type"]

          # ------------------------------------------------------------
          # TILE LAYERS (collision / walls)
          # ------------------------------------------------------------
        when "tilelayer"
          if ["collision", "walls"].include?(layer["name"].downcase)
            layer["data"].each_with_index do |gid, i|
              next if gid == 0

              # Convert global gid → local tile index
              local_id = gid - firstgid

              # Any non-zero tile is a wall
              rows[i / width][i % width] = "#"
            end
          end

          # ------------------------------------------------------------
          # BACKGROUND IMAGE LAYER
          # ------------------------------------------------------------
        when "imagelayer"
          background = File.basename(layer["image"])

          # ------------------------------------------------------------
          # OBJECT LAYERS
          # ------------------------------------------------------------
        when "objectgroup"
          layer["objects"].each do |obj|
            tx = (obj["x"] / tile_w).floor
            ty = (obj["y"] / tile_h).floor   # your map uses top-left origin
            next unless tx.between?(0, width - 1) && ty.between?(0, height - 1)

            name = (obj["name"] || "").downcase

            if name.empty?
              gid = obj["gid"]
              local_id = gid - firstgid

              case local_id
              when 0 then rows[ty][tx] = "S"
              when 1 then rows[ty][tx] = "*"
              when 2 then rows[ty][tx] = "*"
              when 3 then rows[ty][tx] = "V"
              end

            else
              case name
              when "spawn", "player" then rows[ty][tx] = "S"
              when "victory", "end"  then rows[ty][tx] = "V"
              when "star"            then rows[ty][tx] = "*"
              when "checkpoint"      then rows[ty][tx] = "c"
              when "double_jump"     then rows[ty][tx] = "d"
              end
            end
          end
        end
      end

      new(rows, background)
    end

    def solid_tile?(tx, ty)
      return false if tx < 0 || ty < 0 || tx >= @width || ty >= @height
      @wall_sprites.key?(@rows[ty][tx])
    end

    def find_tile(char)
      @rows.each_with_index { |row, y| x = row.index(char); return [x, y] if x }; nil
    end

    def spawn_tile; find_tile('S'); end

    def update
      now = Gosu.milliseconds
      @respawn_timers.each do |pos, time|
        if now >= time
          tx, ty = pos; @rows[ty][tx] = 'd'; @respawn_timers.delete(pos)
        end
      end
    end

    # Detection logic remains consistent with the tile grid
    def victory_at?(px, py)
      return false unless @victory_tile
      vx, vy = @victory_tile
      rect_overlap?(px, py, TILE_SIZE, TILE_SIZE, vx * TILE_SIZE, vy * TILE_SIZE, TILE_SIZE, TILE_SIZE)
    end
    def checkpoint_at?(px, py)
      tx = (px / TILE_SIZE).floor
      ty = (py / TILE_SIZE).floor
      return false unless tx.between?(0, @width - 1) && ty.between?(0, @height - 1)
      @rows[ty][tx] == 'c'
    end

    def collect_star_at?(px, py)
      tx = (px / TILE_SIZE).floor
      ty = (py / TILE_SIZE).floor
      return false unless tx.between?(0, @width - 1) && ty.between?(0, @height - 1)

      if @rows[ty][tx] == '*'
        @rows[ty][tx] = '.'   # remove star
        true
      else
        false
      end
    end

    def collect_powerup_at?(px, py)
      tx = (px / TILE_SIZE).floor
      ty = (py / TILE_SIZE).floor
      return false unless tx.between?(0, @width - 1) && ty.between?(0, @height - 1)

      if @rows[ty][tx] == 'd'
        @rows[ty][tx] = '.'   # remove powerup
        true
      else
        false
      end
    end
    def draw_background(screen_w, screen_h)
      if @background
        path = File.exist?("assets/backgrounds/#{@background}") ? "assets/backgrounds/#{@background}" : "assets/#{@background}"
        @bg_image ||= Gosu::Image.new(path, tileable: true)
      else
        Gosu.draw_rect(0, 0, screen_w, screen_h, Gosu::Color::CYAN)
      end
    end

    def draw(camera_x, camera_y, screen_w, screen_h)
      # Draw the full-level PNG background shifted by camera
      @bg_image.draw(-camera_x, -camera_y, 0) if @bg_image

      first_tx, first_ty = [camera_x / TILE_SIZE, 0].max, [camera_y / TILE_SIZE, 0].max
      last_tx, last_ty   = [(camera_x + screen_w) / TILE_SIZE + 1, @width].min, [(camera_y + screen_h) / TILE_SIZE + 1, @height].min

      (first_ty...last_ty).each do |ty|
        (first_tx...last_tx).each do |tx|
          tile = @rows[ty][tx]
          x, y = tx * TILE_SIZE - camera_x, ty * TILE_SIZE - camera_y
          (@wall_sprites[tile] || @tile_sprites[tile])&.draw(x, y, 1)
        end
      end
    end

    private
    def load_sprites
      @wall_sprites ||= Dir["assets/walls/*.png"].each_with_object({}) { |path, hash|
        fn = File.basename(path, ".png").sub("wall", "")
        key = fn == "" ? "#" : (fn.to_i <= 9 ? fn : (fn.to_i - 10 + 'A'.ord).chr)
        hash[key] = Gosu::Image.new(path)
      }
      @tile_sprites ||= { 'V' => Gosu::Image.new("assets/victory.png"), 'c' => Gosu::Image.new("assets/checkpoint.png"),
                          'd' => Gosu::Image.new("assets/double_jump.png"), '*' => Gosu::Image.new("assets/star.png") }
    end

    def rect_overlap?(x1, y1, w1, h1, x2, y2, w2, h2)
      !(x1 + w1 <= x2 || x1 >= x2 + w2 || y1 + h1 <= y2 || y1 >= y2 + h2)
    end
  end
end