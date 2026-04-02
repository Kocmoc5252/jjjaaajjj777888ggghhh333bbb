//
//  ESPLocalHealthbar.h
//  Сегментированный HP-бар локального игрока слева от ESP.
//  Зелёный → жёлтый (половина) → красный (мало HP).
//

#import <UIKit/UIKit.h>

@interface ESPLocalHealthbar : UIView

- (void)setHealth:(int)health; // 0–100
- (void)setVisible:(BOOL)visible;

@end
