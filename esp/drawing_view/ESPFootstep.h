#pragma once
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

NS_ASSUME_NONNULL_BEGIN

// Одна волна в экранных координатах
typedef struct {
    CGPoint        center;      // экранная точка у ног игрока
    CFTimeInterval birthTime;   // момент создания
    CGFloat        maxRadius;   // финальный радиус px
} ESPFootRipple;

@interface ESPFootstepView : UIView

@property (nonatomic, assign) BOOL    enabled;
@property (nonatomic, assign) CGFloat maxRadius;    // default: 52px
@property (nonatomic, assign) CGFloat duration;     // default: 1.0s
@property (nonatomic, assign) CGFloat lineWidth;    // default: 1.2px
@property (nonatomic, strong) UIColor *rippleColor; // default: cyan

// Вызывать из главного потока: добавить волну в точку экрана
- (void)emitAtPoint:(CGPoint)screenPt;
// Сбросить все волны
- (void)clearAll;

@end

NS_ASSUME_NONNULL_END