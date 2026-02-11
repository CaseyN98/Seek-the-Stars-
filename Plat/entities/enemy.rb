require "chingu"

TILE_SIZE = 32

class Enemy < Chingu::GameObject
  attr_reader :kind

  def initialize(x:, y:, kind:, **options)
    @kind = kind.to_sym
    super(x: x, y: y, **options)
    self.zorder = 50
    setup_graphics
    setup_behavior
  end

  def setup_graphics
    asset_path = "assets/enemys/#{@kind}.png"
    # Fallback if specific asset doesn't exist
    @image = Gosu::Image.new(File.exist?(asset_path) ? asset_path : "assets/player_walk1.png")
  end

  def setup_behavior
    case @kind
    when :npc
      @vx = 1.0
      @walk_range = 64
      @origin_x = x
    when :turret
      @fire_cooldown = 0
      @fire_interval = 120
    end
  end

  def update
    case @kind
    when :npc then update_npc
    when :turret then update_turret
    end
  end

  def update_npc
    self.x += @vx
    if (x - @origin_x).abs > @walk_range
      @vx = -@vx
    end
  end

  def update_turret
    @fire_cooldown -= 1 if @fire_cooldown > 0
    if @fire_cooldown <= 0
      Bullet.create(x: x, y: y - 16, direction: -1)
      @fire_cooldown = @fire_interval
    end
  end

  def draw(camera_x, camera_y)
    @image.draw(x - camera_x, y - @image.height - camera_y, zorder)
  end

  def bbox
    [x, y - @image.height, x + @image.width, y]
  end
end

class Bullet < Chingu::GameObject
  SPEED = 4

  def initialize(x:, y:, direction:, **options)
    @direction = direction
    super(x: x, y: y, **options)
    self.zorder = 60
    @image = Gosu::Image.new("assets/player_walk3.png") # Placeholder for bullet
  end

  def update
    self.x += SPEED * @direction
  end

  def draw(camera_x, camera_y)
    @image.draw(x - camera_x, y - camera_y, zorder, 0.5, 0.5)
  end

  def bbox
    [x - 4, y - 4, x + 4, y + 4]
  end
end

module EnemyFactory
  def self.from_char(char, col, row)
    kind = case char
           when "N" then :npc
           when "S" then :spike
           when "T" then :turret
           else return nil
           end
    { x: col * TILE_SIZE, y: (row + 1) * TILE_SIZE, kind: kind }
  end
end