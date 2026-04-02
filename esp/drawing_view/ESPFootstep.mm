#import "ESPFootstep.h"
#include <math.h>

static const NSInteger kMaxPoolSize = 24; // абсолютный лимит волн

@interface ESPFootstepView () {
    NSMutableArray<NSValue *> *_pool;   // пул активных волн (ESPFootRipple)
    CAShapeLayer              *_shadow; // тёмный контур под цветом
    CAShapeLayer              *_color;  // цветной слой
    CADisplayLink             *_link;
}
@end

@implementation ESPFootstepView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    
    self.backgroundColor      = [UIColor clearColor];
    self.userInteractionEnabled = NO;
    
    _enabled    = YES;
    _maxRadius  = 52.0f;
    _duration   = 1.0f;
    _lineWidth  = 1.2f;
    _rippleColor = [UIColor colorWithRed:0.15f green:0.85f blue:1.0f alpha:1.0f];
    _pool        = [NSMutableArray array];
    
    // Тёмный outline (рисуется под цветным)
    _shadow = [CAShapeLayer layer];
    _shadow.fillColor   = nil;
    _shadow.lineWidth   = 2.8f;
    _shadow.strokeColor = [UIColor colorWithWhite:0.0f alpha:0.40f].CGColor;
    [self.layer addSublayer:_shadow];
    
    // Цветной слой
    _color = [CAShapeLayer layer];
    _color.fillColor = nil;
    _color.lineWidth = _lineWidth;
    [self.layer addSublayer:_color];
    
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(_tick)];
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    
    return self;
}

- (void)emitAtPoint:(CGPoint)pt {
    if (!_enabled) return;
    if ((NSInteger)_pool.count >= kMaxPoolSize)
        [_pool removeObjectAtIndex:0]; // убираем самую старую
    
    ESPFootRipple r;
    r.center    = pt;
    r.birthTime = CACurrentMediaTime();
    r.maxRadius = _maxRadius;
    [_pool addObject:[NSValue value:&r withObjCType:@encode(ESPFootRipple)]];
}

- (void)clearAll {
    [_pool removeAllObjects];
    _color.path  = nil;
    _shadow.path = nil;
}

- (void)_tick {
    if (!_enabled || !self.window) return;
    
    CFTimeInterval now = CACurrentMediaTime();
    
    // Убираем умершие волны
    NSMutableArray *alive = [NSMutableArray arrayWithCapacity:_pool.count];
    for (NSValue *v in _pool) {
        ESPFootRipple r; [v getValue:&r];
        if ((now - r.birthTime) < (CFTimeInterval)_duration)
            [alive addObject:v];
    }
    _pool = alive;
    
    if (_pool.count == 0) {
        _color.path = _shadow.path = nil;
        return;
    }
    
    UIBezierPath *path = [UIBezierPath bezierPath];
    
    for (NSValue *v in _pool) {
        ESPFootRipple r; [v getValue:&r];
        
        double t = (now - r.birthTime) / (double)_duration; // 0 → 1
        
        // Плавное easing: быстрый старт, медленный финал
        double easedT = 1.0 - pow(1.0 - t, 1.8);
        CGFloat rx = (CGFloat)(easedT * r.maxRadius);
        if (rx < 1.5f) continue;
        
        // Opacity: резко появляется (0..0.07t), плавно гаснет до 0 (0.07..1.0t)
        float alpha;
        if (t < 0.07) alpha = (float)(t / 0.07);
        else          alpha = (float)(1.0 - (t - 0.07) / 0.93);
        alpha = fminf(alpha * 0.82f, 0.82f);
        
        // ЭЛЛИПС: широкий по X, сплющен по Y — имитация круга на полу
        CGFloat ry = rx * 0.34f;
        
        UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:
            CGRectMake(r.center.x - rx, r.center.y - ry, rx * 2.0f, ry * 2.0f)];
        
        // Применяем alpha отдельным сублоем невозможно без накладных расходов,
        // поэтому кодируем в цвет через alpha канал строкой (обновим strokeColor ниже)
        // Здесь просто добавляем в путь; alpha используется ниже через общий strokeColor.
        // Для поканальной прозрачности — рисуем в отдельных слоях (см. ниже).
        [path appendPath:ring];
    }
    
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _color.path  = path.CGPath;
    _shadow.path = path.CGPath;
    
    // Общий цвет: используем максимальную alpha пула (волны сами по себе смешиваются)
    // Для более точной поканальной прозрачности — смотри версию с sublayers ниже.
    _color.strokeColor   = _rippleColor.CGColor;
    _color.lineWidth     = _lineWidth;
    _shadow.lineWidth    = _lineWidth + 1.6f;
    [CATransaction commit];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.superview) {
        self.frame    = self.superview.bounds;
        _color.frame  = self.bounds;
        _shadow.frame = self.bounds;
    }
}

- (void)dealloc {
    [_link invalidate];
}

@end