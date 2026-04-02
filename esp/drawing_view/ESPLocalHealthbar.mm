//
//  ESPLocalHealthbar.mm
//  Сегменты: зелёный (100–50%), жёлтый (50–25%), красный (25–0%).
//

#import "ESPLocalHealthbar.h"
#import <QuartzCore/QuartzCore.h>

static const int kSegmentCount = 20;
static const CGFloat kBarWidth = 14.0f;
static const CGFloat kSegmentGap = 2.0f;
static const CGFloat kPadding = 12.0f;
static const CGFloat kCornerRadius = 4.0f;

@interface ESPLocalHealthbar ()
@property (nonatomic, assign) int health;
@property (nonatomic, assign) CGFloat animatedHealth;
@property (nonatomic, assign) BOOL visible;
@end

@implementation ESPLocalHealthbar

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _health = 100;
    _animatedHealth = 100.0f;
    _visible = YES;
    self.backgroundColor = [UIColor clearColor];
    self.userInteractionEnabled = NO;
    return self;
}

- (void)setHealth:(int)health
{
    _health = health < 0 ? 0 : (health > 100 ? 100 : health);
    [self setNeedsDisplay];
}

- (void)setVisible:(BOOL)visible
{
    _visible = visible;
    [self setNeedsDisplay];
}

- (UIColor *)colorForSegmentIndex:(int)idx
{
    // segment 0 = low (red), segment kSegmentCount-1 = high (green)
    float t = (float)idx / (float)(kSegmentCount - 1);
    if (t <= 0.5f) {
        float s = t * 2.0f; // 0..1
        return [UIColor colorWithRed:1.0f green:s blue:0.0f alpha:0.95f];
    } else {
        float s = (t - 0.5f) * 2.0f; // 0..1
        return [UIColor colorWithRed:1.0f - s green:1.0f blue:0.0f alpha:0.95f];
    }
}

- (void)drawRect:(CGRect)rect
{
    if (!_visible) return;

    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGSize size = self.bounds.size;
    if (size.width < 20.0f || size.height < 40.0f) return;

    _animatedHealth += ((CGFloat)_health - _animatedHealth) * 0.12f;

    CGFloat totalHeight = size.height - kPadding * 2.0f;
    if (totalHeight < 20.0f) return;
    CGFloat segHeight = (totalHeight - (CGFloat)(kSegmentCount - 1) * kSegmentGap) / (CGFloat)kSegmentCount;
    if (segHeight < 2.0f) return;
    CGFloat barLeft = kPadding;
    CGFloat barRight = barLeft + kBarWidth;

    // Фон (обводка)
    CGRect bgRect = CGRectMake(barLeft - 2.0f, kPadding - 2.0f,
                               kBarWidth + 4.0f, totalHeight + 4.0f);
    UIBezierPath *bgPath = [UIBezierPath bezierPathWithRoundedRect:bgRect cornerRadius:kCornerRadius + 1.0f];
    [[UIColor colorWithWhite:0.0f alpha:0.6f] setFill];
    [bgPath fill];
    [[UIColor colorWithWhite:1.0f alpha:0.3f] setStroke];
    [bgPath setLineWidth:1.0f];
    [bgPath stroke];

    // Сегменты (снизу вверх: 0% внизу, 100% вверху)
    CGFloat fillRatio = _animatedHealth / 100.0f;
    int fillCount = (int)(fillRatio * (float)kSegmentCount + 0.5f);
    if (fillCount > kSegmentCount) fillCount = kSegmentCount;

    // i=0 сверху, i=19 снизу; заполняем снизу вверх
    for (int i = 0; i < kSegmentCount; i++) {
        int segFromBottom = kSegmentCount - 1 - i;
        BOOL filled = (segFromBottom < fillCount);
        CGFloat y = kPadding + (CGFloat)i * (segHeight + kSegmentGap);
        CGRect segRect = CGRectMake(barLeft, y, kBarWidth, segHeight);

        if (filled) {
            int colorIdx = kSegmentCount - 1 - i;
            UIColor *color = [self colorForSegmentIndex:colorIdx];
            [color setFill];
            UIBezierPath *segPath = [UIBezierPath bezierPathWithRoundedRect:segRect cornerRadius:kCornerRadius - 1.0f];
            [segPath fill];
        } else {
            [[UIColor colorWithWhite:0.15f alpha:0.5f] setFill];
            UIBezierPath *segPath = [UIBezierPath bezierPathWithRoundedRect:segRect cornerRadius:kCornerRadius - 1.0f];
            [segPath fill];
        }
    }
}

@end
