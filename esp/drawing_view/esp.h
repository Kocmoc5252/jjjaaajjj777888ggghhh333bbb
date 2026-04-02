


#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "../helpers/Vector3.h"
#import "../helpers/pid.h"
#import "../unity_api/unity.h"
#import "ESPFootstep.h"

NS_ASSUME_NONNULL_BEGIN

#pragma mark - Types

struct ESPBox {
    Vector3 pos;
    CGFloat width;
    CGFloat height;
    CGFloat health;
    char nickname[48];
};

struct ESPSkeletonSegment {
    CGPoint a;
    CGPoint b;
};

#pragma mark - ESP View

@interface ESP_View : UIView

@property (nonatomic, assign) BOOL espEnabled;  // Главный переключатель ESP
@property (nonatomic, assign) BOOL showBoxes;
@property (nonatomic, assign) BOOL showSkeleton;
@property (nonatomic, assign) BOOL showHitbox;
@property (nonatomic, assign) BOOL showWireframeHands;
@property (nonatomic, assign) NSInteger wireframeHandsStyle; // 0 = default (white), 1 = rainbow
@property (nonatomic, assign) BOOL triggerbotEnabled;
@property (nonatomic, assign) CGFloat triggerbotFov;
@property (nonatomic, assign) NSInteger triggerbotDelay;
@property (nonatomic, assign) BOOL triggerbotVisibleCheck;
@property (nonatomic, assign) BOOL triggerbotDrawFov;
@property (nonatomic, assign) BOOL triggerbotFovCheck;

// Aimbot properties
@property (nonatomic, assign) BOOL aimbotEnabled;
@property (nonatomic, assign) CGFloat aimbotFov;           // радиус FOV в пикселях
@property (nonatomic, assign) BOOL aimbotFovCheck;         // использовать FOV-фильтр
@property (nonatomic, assign) BOOL aimbotDrawFov;          // рисовать круг FOV
@property (nonatomic, assign) CGFloat aimbotSmooth;        // 0 = мгновенно, 1-20 = плавно
@property (nonatomic, assign) NSInteger aimbotHitboxType;  // 0=head, 1=neck, 2=chest, 3=body
@property (nonatomic, assign) BOOL aimbotAutoFire;         // автоматическая стрельба
@property (nonatomic, assign) BOOL aimbotVisibleCheck;     // проверка видимости
@property (nonatomic, assign) BOOL aimbotDebugLog;         // включить отладочные логи

// Smart Target properties
@property (nonatomic, assign) BOOL showSmartTarget;          // вкл/выкл
@property (nonatomic, assign) CGFloat smartTargetFov;        // FOV (px, дефолт 80)
@property (nonatomic, assign) BOOL smartTargetVisibleCheck;  // visible only
@property (nonatomic, assign) BOOL smartTargetShowLine;      // пунктир до кости
@property (nonatomic, assign) BOOL smartTargetNearestBone;   // аимбот → ближайшая кость

@property (nonatomic, assign) BOOL showRain;
@property (nonatomic, assign) BOOL isRainGlowEnabled;
@property (nonatomic, assign) BOOL showSnapline;
@property (nonatomic, assign) BOOL showPlayerNames;
@property (nonatomic, assign) CGFloat nameHueValue;
@property (nonatomic, assign) BOOL showHealth;
@property (nonatomic, assign) BOOL showArmorBar;

// Footstep properties
@property (nonatomic, assign) BOOL showFootsteps;

// Hit marker properties
@property (nonatomic, assign) BOOL showHitMarker;

@property (nonatomic, assign) CGFloat boxBrightnessValue;
@property (nonatomic, assign) CGFloat boxHueValue;
@property (nonatomic, assign) NSInteger boxStyle; // 0 = 3D box, 1 = 3D corners
@property (nonatomic, assign) NSInteger boxFillStyle; // 0 = default (empty), 1 = filled, 2 = gradient
@property (nonatomic, assign) CGFloat boxGradientTopHue;
@property (nonatomic, assign) CGFloat boxGradientTopBrightness;
@property (nonatomic, assign) CGFloat boxGradientBottomHue;
@property (nonatomic, assign) CGFloat boxGradientBottomBrightness;
@property (nonatomic, assign) BOOL isHealthGlowEnabled;
@property (nonatomic, assign) BOOL isNameGlowEnabled;
@property (nonatomic, assign) BOOL isBoxGlowEnabled;
@property (nonatomic, assign) BOOL isSkeletonGlowEnabled;
@property (nonatomic, assign) BOOL showWeaponESP;
@property (nonatomic, assign) NSInteger weaponESPMode; // 0 = Text, 1 = Icon, 2 = Both
@property (nonatomic, assign) CGFloat weaponHueValue;
@property (nonatomic, assign) CGFloat weaponBrightnessValue;
@property (nonatomic, assign) CGFloat skeletonHueValue;
@property (nonatomic, assign) CGFloat skeletonBrightnessValue;

- (instancetype)initWithFrame:(CGRect)frame;
- (void)setBoxes:(NSArray<NSValue *> *)boxes;
- (void)setSkeletonLines:(NSArray<NSValue *> *)segments;
- (void)setHitboxLines:(NSArray<NSValue *> *)segments;
- (void)setBox3DSegments:(NSArray<NSValue *> *)segments;
- (void)setTriggerbotFovSegments:(NSArray<NSValue *> *)segments;
- (void)setAimbotFovSegments:(NSArray<NSValue *> *)segments;
- (void)setPlayerNames:(NSArray<NSDictionary *> *)names;
- (void)setSmartTargetData:(NSArray *)highlight
                   circle:(NSArray *)circle
                     line:(NSArray *)line
                     zone:(int)zone
                  bonePos:(CGPoint)pos;
- (void)updateBoxes;

@end

NS_ASSUME_NONNULL_END
