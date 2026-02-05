// Main/main.dart
import 'dart:async';
import 'dart:math' as math;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/particles.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// --- MAIN ENTRY POINT ---
void main() {
  runApp(const GameApp());
}

// --- FLUTTER WIDGET LAYER ---
class GameApp extends StatelessWidget {
  const GameApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Courier', // Retro feel
      ),
      home: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xff1a1a2e), Color(0xff16213e)], // Darker, sleeker theme
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: FittedBox(
                  child: SizedBox(
                    width: gameWidth,
                    height: gameHeight,
                    child: GameWidget.controlled(
                      gameFactory: BrickBreaker.new,
                      overlayBuilderMap: {
                        'MainMenu': (context, game) => MainMenu(game: game as BrickBreaker),
                        'GameOver': (context, game) => GameOverMenu(game: game as BrickBreaker),
                        'GameHud': (context, game) => GameHud(game: game as BrickBreaker),
                      },
                      initialActiveOverlays: const ['MainMenu'],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --- GAME STATE ENUM ---
enum PlayState { welcome, playing, gameOver, won }

// --- THE FLAME GAME CLASS ---
class BrickBreaker extends FlameGame
    with HasCollisionDetection, KeyboardEvents, TapCallbacks {
  
  BrickBreaker()
      : super(
          camera: CameraComponent.withFixedResolution(
            width: gameWidth,
            height: gameHeight,
          ),
        );

  final rand = math.Random();
  
  // State Management
  final ValueNotifier<int> score = ValueNotifier(0);
  PlayState _playState = PlayState.welcome;
  PlayState get playState => _playState;

  set playState(PlayState state) {
    _playState = state;
    switch (state) {
      case PlayState.welcome:
      case PlayState.gameOver:
      case PlayState.won:
        overlays.add(state == PlayState.welcome ? 'MainMenu' : 'GameOver');
        overlays.remove('GameHud');
        break;
      case PlayState.playing:
        overlays.remove('MainMenu');
        overlays.remove('GameOver');
        overlays.add('GameHud');
        break;
    }
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    camera.viewfinder.anchor = Anchor.topLeft;
    world.add(PlayArea());
    _initializeGameElements();
  }

  void _initializeGameElements() {
    // Just the paddle initially
    world.add(Paddle(
        cornerRadius: const Radius.circular(ballRadius / 2),
        position: Vector2(size.x / 2, size.y * 0.95),
    ));
  }

  // Called when User clicks "Play"
  void startGame() {
    if (playState == PlayState.playing) return;

    score.value = 0;
    playState = PlayState.playing;

    world.removeAll(world.children.query<Ball>());
    world.removeAll(world.children.query<Brick>());
    
    // Reset Paddle Position
    final paddle = world.children.query<Paddle>().first;
    paddle.position = Vector2(size.x / 2, size.y * 0.95);

    // Add Ball
    world.add(Ball(
      difficultyModifier: difficultyModifier,
      radius: ballRadius,
      position: size / 2,
      velocity: Vector2((rand.nextDouble() - 0.5) * size.x, size.y * 0.3)
          .normalized()
          ..scale(size.y / 4),
    ));

    // Generate Bricks
    _generateBricks();
  }

  void _generateBricks() {
    world.addAll([
      for (var i = 0; i < brickColors.length; i++)
        for (var j = 1; j <= 5; j++)
          Brick(
            Vector2(
              (i + 0.5) * brickWidth + (i + 1) * brickGutter,
              (j + 2.0) * brickHeight + j * brickGutter,
            ),
            brickColors[i],
          ),
    ]);
  }

  @override
  void onTapDown(TapDownEvent event) {
    super.onTapDown(event);
    if (playState != PlayState.playing) {
      startGame();
    }
  }

  @override
  KeyEventResult onKeyEvent(KeyEvent event, Set<LogicalKeyboardKey> keysPressed) {
    super.onKeyEvent(event, keysPressed);
    switch (event.logicalKey) {
      case LogicalKeyboardKey.space:
      case LogicalKeyboardKey.enter:
        if (playState != PlayState.playing) startGame();
        break;
    }
    return KeyEventResult.handled;
  }

  @override
  Color backgroundColor() => Colors.transparent; // Let Flutter gradient show
}

// --- COMPONENTS ---

class Ball extends CircleComponent
    with CollisionCallbacks, HasGameReference<BrickBreaker> {
  Ball({
    required this.velocity,
    required super.position,
    required double radius,
    required this.difficultyModifier,
  }) : super(
          radius: radius,
          anchor: Anchor.center,
          paint: Paint()
            ..color = const Color(0xffffffff)
            ..style = PaintingStyle.fill,
          children: [CircleHitbox()],
        );

  final Vector2 velocity;
  final double difficultyModifier;

  @override
  void update(double dt) {
    super.update(dt);
    position += velocity * dt;
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    
    if (other is PlayArea) {
      if (intersectionPoints.first.y <= 0) {
        velocity.y = -velocity.y;
      } else if (intersectionPoints.first.x <= 0) {
        velocity.x = -velocity.x;
      } else if (intersectionPoints.first.x >= game.width) {
        velocity.x = -velocity.x;
      } else if (intersectionPoints.first.y >= game.height) {
        game.playState = PlayState.gameOver;
        removeFromParent();
      }
    } else if (other is Paddle) {
      velocity.y = -velocity.y;
      velocity.x = velocity.x +
          (position.x - other.position.x) / other.size.x * game.width * 0.3;
      
      // Add a slight "squash" effect to paddle for juice
      other.add(
        ScaleEffect.to(
          Vector2(1.1, 0.9),
          EffectController(duration: 0.1, reverseDuration: 0.1),
        ),
      );
    } else if (other is Brick) {
      if (position.y < other.position.y - other.size.y / 2) {
        velocity.y = -velocity.y;
      } else if (position.y > other.position.y + other.size.y / 2) {
        velocity.y = -velocity.y;
      } else if (position.x < other.position.x) {
        velocity.x = -velocity.x;
      } else if (position.x > other.position.x) {
        velocity.x = -velocity.x;
      }
      velocity.setFrom(velocity * difficultyModifier);
    }
  }
}

class Paddle extends PositionComponent
    with DragCallbacks, HasGameReference<BrickBreaker>, KeyboardHandler {
  Paddle({
    required this.cornerRadius,
    required super.position,
  }) : super(
    size: Vector2(paddleWidth, paddleHeight),
    anchor: Anchor.center, 
    children: [RectangleHitbox()]
  );

  final Radius cornerRadius;
  final _paint = Paint()..color = const Color(0xff4cc9f0)..style = PaintingStyle.fill;

  @override
  void update(double dt) {
    super.update(dt);
    // Keyboard Movement
    final keysPressed = HardwareKeyboard.instance.logicalKeysPressed;
    if (keysPressed.contains(LogicalKeyboardKey.arrowLeft) ||
        keysPressed.contains(LogicalKeyboardKey.keyA)) {
      position.x = (position.x - (dt * 600)).clamp(width / 2, game.width - width / 2);
    } else if (keysPressed.contains(LogicalKeyboardKey.arrowRight) ||
        keysPressed.contains(LogicalKeyboardKey.keyD)) {
      position.x = (position.x + (dt * 600)).clamp(width / 2, game.width - width / 2);
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size.toSize(), cornerRadius),
      _paint,
    );
    // Add a highlight
    canvas.drawRRect(
        RRect.fromRectAndRadius(Offset(5, 5) & (size - Vector2(10, 10)).toSize(), cornerRadius),
        Paint()..color = Colors.white.withOpacity(0.1));
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    if (game.playState != PlayState.playing) return;
    super.onDragUpdate(event);
    position.x = (position.x + event.localDelta.x).clamp(width / 2, game.width - width / 2);
  }
}

class Brick extends RectangleComponent
    with CollisionCallbacks, HasGameReference<BrickBreaker> {
  Brick(Vector2 position, Color color)
      : super(
          position: position,
          size: Vector2(brickWidth, brickHeight),
          anchor: Anchor.center,
          paint: Paint()..color = color..style = PaintingStyle.fill,
          children: [RectangleHitbox()],
        );

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    
    // 1. Update Score
    game.score.value++;
    
    // 2. Particle Explosion (The Juice!)
    game.world.add(
      ParticleSystemComponent(
        position: position,
        particle: Particle.generate(
          count: 20,
          lifespan: 0.8,
          generator: (i) => AcceleratedParticle(
            acceleration: Vector2(0, 300), // Gravity
            speed: Vector2(
                (game.rand.nextDouble() - 0.5) * 400, 
                (game.rand.nextDouble() - 0.5) * 400
            ),
            child: CircleParticle(
              radius: 4.0,
              paint: Paint()..color = paint.color.withOpacity(0.6),
            ),
          ),
        ),
      ),
    );

    // 3. Remove Brick
    removeFromParent();

    // 4. Check Win Condition
    if (game.world.children.query<Brick>().length <= 1) {
      game.playState = PlayState.won;
    }
  }
}

class PlayArea extends RectangleComponent with HasGameReference<BrickBreaker> {
  PlayArea() : super(children: [RectangleHitbox()]);

  @override
  Future<void> onLoad() async {
    super.onLoad();
    size = Vector2(game.width, game.height);
  }
}

// --- UI OVERLAYS (FLUTTER) ---

class MainMenu extends StatelessWidget {
  final BrickBreaker game;
  const MainMenu({super.key, required this.game});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'NEON BREAKER',
            style: TextStyle(
              fontSize: 60, 
              color: Colors.white, 
              fontWeight: FontWeight.bold,
              shadows: [Shadow(blurRadius: 20, color: Colors.blue)],
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () => game.startGame(),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 15),
            ),
            child: const Text('START', style: TextStyle(fontSize: 24, color: Colors.black)),
          ),
        ],
      ),
    );
  }
}

class GameOverMenu extends StatelessWidget {
  final BrickBreaker game;
  const GameOverMenu({super.key, required this.game});

  @override
  Widget build(BuildContext context) {
    final isWon = game.playState == PlayState.won;
    return Center(
      child: Container(
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.8),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isWon ? Colors.green : Colors.red, width: 3),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
             Text(
              isWon ? 'YOU WON!' : 'GAME OVER',
              style: TextStyle(fontSize: 50, color: isWon ? Colors.greenAccent : Colors.redAccent, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ValueListenableBuilder<int>(
              valueListenable: game.score,
              builder: (context, score, child) => Text(
                'Score: $score',
                style: const TextStyle(fontSize: 30, color: Colors.white),
              ),
            ),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: () => game.startGame(),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.white),
              child: const Text('RETRY', style: TextStyle(fontSize: 20, color: Colors.black)),
            ),
          ],
        ),
      ),
    );
  }
}

class GameHud extends StatelessWidget {
  final BrickBreaker game;
  const GameHud({super.key, required this.game});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          ValueListenableBuilder<int>(
            valueListenable: game.score,
            builder: (context, score, child) => Text(
              'SCORE: $score',
              style: const TextStyle(fontSize: 24, color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

// --- CONSTANTS & CONFIG ---

const brickColors = [
  Color(0xfff94144), Color(0xfff3722c), Color(0xfff8961e),
  Color(0xfff9844a), Color(0xfff9c74f), Color(0xff90be6d),
  Color(0xff43aa8b), Color(0xff4d908e), Color(0xff277da1),
  Color(0xff577590),
];

const gameWidth = 820.0;
const gameHeight = 1600.0;
const ballRadius = gameWidth * 0.02;
const paddleWidth = gameWidth * 0.25;
const paddleHeight = ballRadius * 2.5;
const brickGutter = gameWidth * 0.015;
final brickWidth = (gameWidth - (brickGutter * (brickColors.length + 1))) / brickColors.length;
const brickHeight = gameHeight * 0.03;
const difficultyModifier = 1.05;