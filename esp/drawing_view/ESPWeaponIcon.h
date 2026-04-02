#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <mach/mach.h>
#import "../unity_api/unity.h"

void ESPWeaponIcon_Add(
    uint64_t playerAddr,
    task_t task,
    uint64_t camera,
    CGFloat w2sW,
    CGFloat w2sH,
    int mode,
    CGFloat weaponHue,
    CGFloat weaponBrightness,
    NSMutableArray *outSegments
);
