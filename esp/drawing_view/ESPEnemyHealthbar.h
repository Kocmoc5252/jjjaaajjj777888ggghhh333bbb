//
//  ESPEnemyHealthbar.h
//  HP-бар в стиле so2-recode с плавной анимацией и градиентом
//

#import <UIKit/UIKit.h>

@interface ESPEnemyHealthbar : UIView

@property (nonatomic) BOOL isVertical;

- (void)setHealth:(int)health;
- (void)setPlayerId:(int)playerId;  // Для плавной анимации

@end
