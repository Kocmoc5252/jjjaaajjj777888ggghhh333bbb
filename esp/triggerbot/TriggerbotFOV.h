//
//  TriggerbotFOV.h
//  Отрисовка FOV круга для триггербота
//

#ifndef TriggerbotFOV_h
#define TriggerbotFOV_h

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

// Добавляет FOV круг в массив сегментов
void TriggerbotFOV_Draw(CGFloat centerX, CGFloat centerY, CGFloat radius, NSMutableArray *outSegments);

#endif /* TriggerbotFOV_h */
