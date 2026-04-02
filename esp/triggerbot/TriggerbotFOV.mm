//
//  TriggerbotFOV.mm
//  Отрисовка FOV круга для триггербота
//

#import "TriggerbotFOV.h"
#import "../drawing_view/esp.h"
#import <math.h>

void TriggerbotFOV_Draw(CGFloat centerX, CGFloat centerY, CGFloat radius, NSMutableArray *outSegments)
{
    if (!outSegments || radius <= 0) return;
    
    // Рисуем круг из сегментов (36 сегментов = 10 градусов каждый)
    const int segments = 36;
    const CGFloat angleStep = (2.0 * M_PI) / segments;
    
    for (int i = 0; i < segments; i++) {
        CGFloat angle1 = i * angleStep;
        CGFloat angle2 = (i + 1) * angleStep;
        
        CGPoint p1 = CGPointMake(centerX + radius * cos(angle1), 
                                 centerY + radius * sin(angle1));
        CGPoint p2 = CGPointMake(centerX + radius * cos(angle2), 
                                 centerY + radius * sin(angle2));
        
        ESPSkeletonSegment seg = { p1, p2 };
        [outSegments addObject:[NSValue valueWithBytes:&seg objCType:@encode(ESPSkeletonSegment)]];
    }
    
    // Добавляем крестик в центре (для точности прицеливания)
    CGFloat crossSize = 4.0f;
    
    // Горизонтальная линия
    ESPSkeletonSegment hLine = {
        CGPointMake(centerX - crossSize, centerY),
        CGPointMake(centerX + crossSize, centerY)
    };
    [outSegments addObject:[NSValue valueWithBytes:&hLine objCType:@encode(ESPSkeletonSegment)]];
    
    // Вертикальная линия
    ESPSkeletonSegment vLine = {
        CGPointMake(centerX, centerY - crossSize),
        CGPointMake(centerX, centerY + crossSize)
    };
    [outSegments addObject:[NSValue valueWithBytes:&vLine objCType:@encode(ESPSkeletonSegment)]];
}
