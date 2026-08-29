require 'gosu'
require_relative 'player'
require_relative 'enemy'
DEBUG_FONT = Gosu::Font.new(40) unless defined?(DEBUG_FONT)
SMALL_FONT = Gosu::Font.new(24)

class GameWindow < Gosu::Window
  def initialize
    super Gosu.screen_width, Gosu.screen_height, true
    self.caption = "My Gosu Game"
    setup_game
  end

  def setup_game
    @player = Player.new
    $game_window = self
    @phases = [:chipchapa, :huh, :yagi, :paku]
    @phase = :yagi
    @spawn_enemies = []
    @phase_timer = Gosu.milliseconds
    @phase_duration = 50000
    @enemy_spawn_timer = Gosu.milliseconds
    change_enemy
    @game_state = :playing
    @result_text_scale = 0.0
    @result_text_color = Gosu::Color.new(255, 255, 255, 255)
    @score = 0
    @hit_effects = []
    @defeat_sound = Gosu::Sample.new('sound/player_shot.wav')
  end

  def update
    if @game_state != :playing
      # ゲーム終了後はアニメーションだけ更新
      @result_text_scale = [@result_text_scale + 0.02, 2.0].min
      @result_text_color.alpha = (Math.sin(Gosu.milliseconds / 500.0) * 127 + 127).to_i
      return
    end

    @player.update
    update_phase
    current_update
    hit_judgment
    @spawn_enemies.each(&:update)
    @spawn_enemies.reject!(&:off_screen?)
    newly_defeated = @spawn_enemies.select(&:dead?)
    newly_defeated.each { @defeat_sound.play(0.9, 0.6) }
    @spawn_enemies.reject!(&:dead?)
    @hit_effects.each(&:update)
    @hit_effects.reject!(&:done?)
    check_game_end
  end

  def draw
    @spawn_enemies.each(&:draw)
    @player.draw
    @hit_effects.each(&:draw)
    draw_enemy_hp_bar
    draw_score
    draw_game_end
  end

  def button_down(id)
    case id
    when Gosu::KB_ESCAPE
      close
    when Gosu::KB_W
      @player.player_bullet_change("w")
    when Gosu::KB_A
      @player.player_bullet_change("a")
    when Gosu::KB_S
      @player.player_bullet_change("s")
    when Gosu::KB_D
      @player.player_bullet_change("d")
    when Gosu::KB_SPACE
      @player.attack if @game_state == :playing
    when Gosu::KB_R
      setup_game if @game_state != :playing
    end
    if @player.player_bullet != :laser
      @player.stop_laser
    end
  end

  def button_up(id)
    case id
    when Gosu::KB_SPACE
      if @player.player_bullet == :charge_bullet
        @player.release_charge
      elsif @player.player_bullet == :laser
        @player.stop_laser
      end
    end
  end

  def current_update
    if @phase == :chipchapa
      current_hp = @spawn_enemies.first&.hp || Enemy::MAX_HP
      current_time = Gosu.milliseconds
      if current_time - @enemy_spawn_timer > 2000
        @enemy_spawn_timer = current_time
        new_enemy = ChipChapa.new
        new_enemy.inherit_hp(current_hp)
        @spawn_enemies << new_enemy
      end
    end
  end

  def update_phase
    current_time = Gosu.milliseconds
    if current_time - @phase_timer > @phase_duration
      # フェーズ切替前にHPを保存してリセットを防ぐ
      saved_hp = @spawn_enemies.first&.hp || Enemy::MAX_HP
      @phase = @phases.sample
      @spawn_enemies = []
      change_enemy(saved_hp)
      @phase_timer = current_time
    end
  end

  def change_enemy(inherited_hp = nil)
    current_hp = inherited_hp || @spawn_enemies.first&.hp || Enemy::MAX_HP
    case @phase
    when :huh
      new_enemy = Huh.new
    when :yagi
      new_enemy = Yagi.new
    when :paku
      new_enemy = Paku.new
    when :chipchapa
      new_enemy = ChipChapa.new
    end
    new_enemy.inherit_hp(current_hp)
    @spawn_enemies << new_enemy
  end

  def hit_judgment
    @spawn_enemies.each do |enemy|
      # プレイヤー ← 敵弾の判定
      enemy.attack_bullets.each do |bullet|
        if Gosu.distance(bullet.x, bullet.y, @player.x, @player.y) <= 50
          @player.damage(bullet.power)
          bullet.remove
        end
      end

      # プレイヤー ← 敵体当たりの判定
      if Gosu.distance(enemy.x, enemy.y, @player.x, @player.y) < 70
        @player.damage(1)
      end

      if enemy.is_a?(Yagi)
        enemy.attack_bullets.each do |bomb|
          if bomb.explosion && bomb.hit?(@player.x, @player.y, @player.width, @player.height)
            @player.damage(bomb.bomb_effect_power)
          end
        end
      end

      # 敵 ← プレイヤー弾の判定
      @player.bullets.each do |bullet|
        if enemy.hit?(bullet.x, bullet.y)
          dmg = bullet.power.to_i
          enemy.damage(dmg)
          @score += dmg
          @hit_effects << HitEffect.new(bullet.x, bullet.y, dmg)
          bullet.remove
        elsif bullet.is_a?(Laser) && bullet.hit?(enemy)
          dmg = bullet.power.to_i
          enemy.damage(dmg)
          @score += dmg
        end
      end
    end
  end

  def check_game_end
    if @player.hp <= 0
      @game_state = :lose
      @result_text_scale = 0.0
      @player.stop_all_attacks
    elsif @spawn_enemies.empty?
      @game_state = :win
      @result_text_scale = 0.0
      @player.stop_all_attacks
    end
  end

  def draw_enemy_hp_bar
    return if @spawn_enemies.empty?
    enemy = @spawn_enemies.first
    bar_width = 400
    bar_height = 24
    bar_x = Gosu.screen_width / 2 - bar_width / 2
    bar_y = 16

    Gosu.draw_rect(bar_x, bar_y, bar_width, bar_height, Gosu::Color::GRAY, 3)
    hp_ratio = [[enemy.hp.to_f / Enemy::MAX_HP, 1.0].min, 0.0].max
    bar_color = hp_ratio > 0.5 ? Gosu::Color::GREEN : (hp_ratio > 0.25 ? Gosu::Color::YELLOW : Gosu::Color::RED)
    Gosu.draw_rect(bar_x, bar_y, bar_width * hp_ratio, bar_height, bar_color, 4)
    SMALL_FONT.draw_text("ENEMY HP", bar_x, bar_y - 22, 5, 1, 1, Gosu::Color::WHITE)
  end

  def draw_score
    SMALL_FONT.draw_text("SCORE: #{@score}", Gosu.screen_width - 220, 16, 5, 1, 1, Gosu::Color::WHITE)
  end

  def draw_game_end
    return if @game_state == :playing

    text = @game_state == :win ? "YOU WIN!" : "YOU LOSE..."
    scale = @result_text_scale
    color = @result_text_color

    text_width = DEBUG_FONT.text_width(text) * scale
    x = Gosu.screen_width / 2 - text_width / 2
    y = Gosu.screen_height / 2 - (DEBUG_FONT.height * scale) / 2

    DEBUG_FONT.draw_text(text, x, y, 10, scale, scale, color)

    score_text = "SCORE: #{@score}"
    score_width = DEBUG_FONT.text_width(score_text) * 1.2
    DEBUG_FONT.draw_text(score_text, Gosu.screen_width / 2 - score_width / 2, y + 80, 10, 1.2, 1.2, Gosu::Color::YELLOW)

    restart_text = "Press R to Restart  /  ESC to Quit"
    restart_width = SMALL_FONT.text_width(restart_text)
    SMALL_FONT.draw_text(restart_text, Gosu.screen_width / 2 - restart_width / 2, y + 140, 10, 1, 1, Gosu::Color::WHITE)
  end
end

window = GameWindow.new
window.show
