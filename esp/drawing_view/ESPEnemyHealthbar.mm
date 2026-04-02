//
//  ESPEnemyHealthbar.mm
//  HP-бар в стиле so2-recode с плавной анимацией и градиентом
//

#import "ESPEnemyHealthbar.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kBarWidth = 4.0f;  // Ширина бара (как в so2-recode)
static const CGFloat kBarOffset = 5.0f;  // Отступ от бокса

// Статический массив для хранения предыдущего HP каждого игрока (для плавной анимации)
static CGFloat s_prevPlayerHP[32] = {0};

@interface ESPEnemyHealthbar ()
@property (nonatomic, assign) int health;
@property (nonatomic, assign) int playerId;  // ID игрока для анимации
@end

@implementation ESPEnemyHealthbar

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _health = 100;
    _playerId = 0;
    self.backgroundColor = [UIColor clearColor];
    self.userInteractionEnabled = NO;
    return self;
}

- (void)setHealth:(int)health
{
    _health = health < 0 ? 0 : (health > 100 ? 100 : health);
    [self setNeedsDisplay];
}

- (void)setPlayerId:(int)playerId
{
    _playerId = playerId % 32;  // Ограничиваем 0-31
}

- (void)drawRect:(CGRect)rect
{
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    // Плавная анимация здоровья (как в so2-recode)
    CGFloat currentHP = s_prevPlayerHP[_playerId];
    if (currentHP > _health) {
        // Плавное уменьшение (200 HP в секунду)
        CGFloat deltaTime = 1.0f / 60.0f;  // Примерно 60 FPS
        s_prevPlayerHP[_playerId] -= 200.0f * deltaTime;
        if (s_prevPlayerHP[_playerId] < _health) {
            s_prevPlayerHP[_playerId] = _health;
        }
    } else {
        s_prevPlayerHP[_playerId] = _health;
    }
    
    CGFloat animatedHealth = s_prevPlayerHP[_playerId];

    if (self.isVertical) {
        [self drawVerticalBar:ctx animatedHealth:animatedHealth];
    } else {
        [self drawHorizontalBar:ctx animatedHealth:animatedHealth];
    }
    
    // Перерисовать через 16ms для плавной анимации
    if (currentHP > _health) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.016 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self setNeedsDisplay];
        });
    }
}

- (void)drawHorizontalBar:(CGContextRef)ctx animatedHealth:(CGFloat)animatedHealth
{
    CGFloat totalHeight = self.bounds.size.height;
    CGFloat totalWidth = kBarWidth;
    
    if (totalHeight < 20.0f) return;

    // Позиция: справа от бокса (как у тебя)
    CGFloat barLeft = self.bounds.size.width - kBarWidth - 1.0f;
    CGFloat barTop = 0.0f;

    // Черный фон (полупрозрачный, как в so2-recode)
    CGRect bgRect = CGRectMake(barLeft, barTop, totalWidth, totalHeight);
    CGContextSetRGBFillColor(ctx, 0.0f, 0.0f, 0.0f, 0.47f);  // 120/255 = 0.47
    CGContextFillRect(ctx, bgRect);

    // Вычислить высоту заполненной части (снизу вверх)
    CGFloat fillRatio = animatedHealth / 100.0f;
    CGFloat fillHeight = fillRatio * totalHeight;

    if (fillHeight > 0.1f) {
        // Градиент: зеленый (100% HP) → красный (0% HP)
        // Чем ниже HP, тем краснее
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        
        CGFloat locations[4] = { 0.0f, 0.25f, 0.5f, 1.0f };
        CGFloat colors[16] = {
            1.0f, 0.0f, 0.0f, 1.0f,    // Красный (верх - 0% HP)
            1.0f, 0.5f, 0.0f, 1.0f,    // Оранжевый (25% HP)
            1.0f, 1.0f, 0.0f, 1.0f,    // Желтый (50% HP)
            0.0f, 1.0f, 0.0f, 1.0f     // Зеленый (низ - 100% HP)
        };
        CGGradientRef gradient = CGGradientCreateWithColorComponents(colorSpace, colors, locations, 4);
        
        // Рисовать заполненную часть снизу вверх
        CGFloat fillTop = barTop + (totalHeight - fillHeight);
        CGRect fillRect = CGRectMake(barLeft, fillTop, totalWidth, fillHeight);
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, fillRect);
        
        // Градиент снизу вверх (зеленый внизу, красный вверху)
        CGPoint startPoint = CGPointMake(barLeft, barTop + totalHeight);
        CGPoint endPoint = CGPointMake(barLeft, barTop);
        CGContextDrawLinearGradient(ctx, gradient, startPoint, endPoint, 0);
        
        CGContextRestoreGState(ctx);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(colorSpace);
    }

    // Черная обводка (толщина 2px, как в so2-recode)
    CGRect outlineRect = CGRectMake(barLeft - 1.0f, barTop - 1.0f, totalWidth + 2.0f, totalHeight + 2.0f);
    CGContextSetRGBStrokeColor(ctx, 0.0f, 0.0f, 0.0f, 1.0f);
    CGContextSetLineWidth(ctx, 2.0f);
    CGContextStrokeRect(ctx, outlineRect);
}

- (void)drawVerticalBar:(CGContextRef)ctx animatedHealth:(CGFloat)animatedHealth
{
    // Вертикальный бар (если понадобится)
    CGFloat totalWidth = self.bounds.size.width;
    CGFloat totalHeight = kBarWidth;
    
    if (totalWidth < 20.0f) return;

    CGFloat barLeft = 0.0f;
    CGFloat barTop = 0.0f;

    // Черный фон
    CGRect bgRect = CGRectMake(barLeft, barTop, totalWidth, totalHeight);
    CGContextSetRGBFillColor(ctx, 0.0f, 0.0f, 0.0f, 0.47f);
    CGContextFillRect(ctx, bgRect);

    // Вычислить ширину заполненной части
    CGFloat fillRatio = animatedHealth / 100.0f;
    CGFloat fillWidth = fillRatio * totalWidth;

    if (fillWidth > 0.1f) {
        // Градиент слева направо
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        
        CGFloat locations[4] = { 0.0f, 0.25f, 0.5f, 1.0f };
        CGFloat colors[16] = {
            1.0f, 0.0f, 0.0f, 1.0f,    // Красный (слева - 0% HP)
            1.0f, 0.5f, 0.0f, 1.0f,    // Оранжевый
            1.0f, 1.0f, 0.0f, 1.0f,    // Желтый
            0.0f, 1.0f, 0.0f, 1.0f     // Зеленый (справа - 100% HP)
        };
        CGGradientRef gradient = CGGradientCreateWithColorComponents(colorSpace, colors, locations, 4);
        
        CGRect fillRect = CGRectMake(barLeft, barTop, fillWidth, totalHeight);
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, fillRect);
        
        CGPoint startPoint = CGPointMake(barLeft, barTop);
        CGPoint endPoint = CGPointMake(barLeft + fillWidth, barTop);
        CGContextDrawLinearGradient(ctx, gradient, startPoint, endPoint, 0);
        
        CGContextRestoreGState(ctx);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(colorSpace);
    }

    // Черная обводка
    CGRect outlineRect = CGRectMake(barLeft - 1.0f, barTop - 1.0f, totalWidth + 2.0f, totalHeight + 2.0f);
    CGContextSetRGBStrokeColor(ctx, 0.0f, 0.0f, 0.0f, 1.0f);
    CGContextSetLineWidth(ctx, 2.0f);
    CGContextStrokeRect(ctx, outlineRect);
}

@end