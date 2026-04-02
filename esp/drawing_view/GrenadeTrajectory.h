//
//  GrenadeTrajectory.h
//  LitvinTap
//

#import <Foundation/Foundation.h>

@interface GrenadeTrajectory : NSObject

+ (instancetype)sharedInstance;

// Enable/disable grenade practice mode
- (void)setGrenadePracticeEnabled:(BOOL)enabled;
- (BOOL)isGrenadePracticeEnabled;

@end
