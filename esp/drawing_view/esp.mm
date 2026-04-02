

#import "esp.h"
#import "ESPDraw.h"
#import "ESPBulletTracer.h"
#import "ESPHealthbar.h"
#import "ESPEnemyHealthbar.h"
#import "ESPPlayerName.h"
#import "ESPWeapon.h"
#import "ESPWeaponIcon.h"
#import "ESPGrenade.h"
#import "ESPDroppedWeapon.h"
#import "ESPSkeleton.h"
#import "ESPHitbox.h"
#import "ESPWireframeHands.h"
#import "../triggerbot/Triggerbot.h"
#import "../triggerbot/TriggerbotFOV.h"
#import "../aimbot/Aimbot.h"
#import "../aimbot/ESPSmartTarget.h"
#import "ESP2DBox.h"
#import "ESP2DCorner.h"
#import "ESPBox3D.h"
#import "ESPCorner3D.h"
#import "ESPRain.h"
#import "../misc/HitSound.h"
#import "../misc/KillSound.h"
// #import "ESPFootstep.h"  // DISABLED - not needed
// ESPBoxFill removed - code moved inline
#import <Foundation/Foundation.h>
#include <math.h>
#include <map>

// Global ESP settings (accessed from menu)
BOOL g_ESPHealthbarEnabled = NO;
BOOL g_ESPPlayerNameEnabled = NO;
UIColor *g_ESPPlayerNameColor = nil;
CGFloat g_rainColorHue = 0.55;  // Default blue
CGFloat g_bulletTracerColorHue = 0.0;  // Default red

// Dead player tracking for fade out animation
struct DeadPlayerInfo {
    mach_vm_address_t playerAddr;
    NSTimeInterval deathTime;
    CGFloat fadeAlpha;  // 1.0 -> 0.0
};
static std::vector<DeadPlayerInfo> g_deadPlayers;
static const NSTimeInterval kFadeOutDuration = 0.5;  // 0.5 seconds

// Footstep DISABLED
// struct FootstepState {
//     float lastX, lastY, lastZ;
//     CFTimeInterval lastEmitTime;
// };
// static std::map<mach_vm_address_t, FootstepState> sFootstepStates;


#pragma mark - Constants

static NSString *const kESPDebugInfoNotification   = @"ESP_DebugInfo";
static NSString *const kESPSettingsChangedNotification = @"ESPSettingsChanged";
static const CGFloat kCornerBoxLength = 8.0f;
static const CGFloat kMarkerSize = 6.0f;

static void addMarkerAt(CGPoint center, NSMutableArray *outSegments)
{
    if (!outSegments) return;
    CGFloat h = kMarkerSize / 2.0f;
    CGFloat l = center.x - h, r = center.x + h, t = center.y - h, b = center.y + h;
    ESPSkeletonSegment s1 = { CGPointMake(l, t), CGPointMake(r, t) };
    ESPSkeletonSegment s2 = { CGPointMake(r, t), CGPointMake(r, b) };
    ESPSkeletonSegment s3 = { CGPointMake(r, b), CGPointMake(l, b) };
    ESPSkeletonSegment s4 = { CGPointMake(l, b), CGPointMake(l, t) };
    [outSegments addObject:[NSValue valueWithBytes:&s1 objCType:@encode(ESPSkeletonSegment)]];
    [outSegments addObject:[NSValue valueWithBytes:&s2 objCType:@encode(ESPSkeletonSegment)]];
    [outSegments addObject:[NSValue valueWithBytes:&s3 objCType:@encode(ESPSkeletonSegment)]];
    [outSegments addObject:[NSValue valueWithBytes:&s4 objCType:@encode(ESPSkeletonSegment)]];
}

#pragma mark - Helpers (Photon health)

static int readHealthFromPhoton(task_t task, mach_vm_address_t playerAddr)
{
    if (!playerAddr || !task) return 100;
    mach_vm_address_t photon = Read<mach_vm_address_t>(playerAddr + 0x158, task);
    if (!photon) return 100;
    mach_vm_address_t customProps = Read<mach_vm_address_t>(photon + 0x38, task);
    if (!customProps) return 100;

    using dict_t = Dictionary<mach_vm_address_t, mach_vm_address_t>;
    dict_t dict(task, (uintptr_t)customProps);
    auto r = dict.get_Remote();
    if (!r.entries || r.count <= 0) return 100;

    uintptr_t entriesAddr = (uintptr_t)r.entries;
    monoArray<dict_t::Entry> entries(task, entriesAddr);
    int cap = entries.get_Length();
    for (int i = 0; i < cap; ++i) {
        dict_t::Entry e = entries[i];
        if (e.hashCode < 0 || !e.key) continue;
        if (Read<int>(e.key + 0x10, task) != 6) continue;
        if (Read<uint16_t>(e.key + 0x14, task) != 'h') continue;
        if (Read<uint16_t>(e.key + 0x16, task) != 'e') continue;
        if (Read<uint16_t>(e.key + 0x18, task) != 'a') continue;
        if (Read<uint16_t>(e.key + 0x1A, task) != 'l') continue;
        if (Read<uint16_t>(e.key + 0x1C, task) != 't') continue;
        if (Read<uint16_t>(e.key + 0x1E, task) != 'h') continue;
        if (!e.value) return 100;
        int health = Read<int>(e.value + 0x10, task);
        return health < 0 ? 0 : (health > 100 ? 100 : health);
    }
    return 100;
}

#pragma mark - Helpers (Color & paths)

static UIColor *espColorWithHue(CGFloat hue, CGFloat brightness)
{
    // Правильная конвертация hue и brightness в цвет
    // hue: 0-1 (0=красный, 0.33=зелёный, 0.66=синий)
    // brightness: 0-1 (0=чёрный, 1=яркий)
    return [UIColor colorWithHue:hue saturation:1.0 brightness:brightness alpha:1.0];
}

static UIBezierPath *espCornerBoxPath(CGFloat x, CGFloat y, CGFloat w, CGFloat h)
{
    CGFloat cl = MIN(kCornerBoxLength, MIN(w, h) * 0.5f);
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(x, y + cl)];
    [path addLineToPoint:CGPointMake(x, y)];
    [path addLineToPoint:CGPointMake(x + cl, y)];
    [path moveToPoint:CGPointMake(x + w - cl, y)];
    [path addLineToPoint:CGPointMake(x + w, y)];
    [path addLineToPoint:CGPointMake(x + w, y + cl)];
    [path moveToPoint:CGPointMake(x + w, y + h - cl)];
    [path addLineToPoint:CGPointMake(x + w, y + h)];
    [path addLineToPoint:CGPointMake(x + w - cl, y + h)];
    [path moveToPoint:CGPointMake(x + cl, y + h)];
    [path addLineToPoint:CGPointMake(x, y + h)];
    [path addLineToPoint:CGPointMake(x, y + h - cl)];
    return path;
}

#pragma mark - ESP View (Private)

@interface ESP_View ()
// Data arrays (будут передаваться в ImGui renderer)
@property (nonatomic, copy) NSArray<NSValue *> *boxesData;
@property (nonatomic, copy) NSArray<NSValue *> *skeletonLinesData;
@property (nonatomic, copy) NSArray<NSValue *> *hitboxLinesData;
@property (nonatomic, copy) NSArray<NSValue *> *rainLinesData;
@property (nonatomic, copy) NSArray<NSValue *> *box3DSegmentsData;
@property (nonatomic, copy) NSArray<NSValue *> *tracerSegmentsData;
@property (nonatomic, copy) NSArray<NSValue *> *triggerbotFovSegmentsData;
@property (nonatomic, copy) NSArray<NSValue *> *aimbotFovSegmentsData;
@property (nonatomic, copy) NSArray *enemyHealthbarInfos;
@property (nonatomic, copy) NSArray *playerNamesData;
@property (nonatomic, copy) NSArray<NSValue *> *smartHighlightData;
@property (nonatomic, copy) NSArray<NSValue *> *smartCircleData;
@property (nonatomic, copy) NSArray<NSValue *> *smartLineData;
@property (nonatomic, assign) int smartCurrentZone;
@property (nonatomic, assign) CGPoint smartBonePos;
@property (nonatomic, assign) BOOL aimbotTargetVisible;
@property (nonatomic, assign) CFTimeInterval lastUpdateTime;

// CAShapeLayer for rendering (temporary until ImGui integration)
@property (nonatomic, strong) CAShapeLayer *boxLayer;
@property (nonatomic, strong) CAShapeLayer *skeletonLayer;
@property (nonatomic, strong) CAShapeLayer *fovLayer;
@end

#pragma mark - ESP View

@implementation ESP_View

- (instancetype)initWithFrame:(CGRect)frame
{
    NSLog(@"[ESP_View] ===== INIT WITH FRAME START =====");
    NSLog(@"[ESP_View] Frame: %@", NSStringFromCGRect(frame));
    
    if (self = [super initWithFrame:frame]) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.userInteractionEnabled = NO;
        
        // Create CAShapeLayers for rendering
        _boxLayer = [CAShapeLayer layer];
        _boxLayer.strokeColor = [UIColor greenColor].CGColor;
        _boxLayer.fillColor = nil;
        _boxLayer.lineWidth = 2.0;
        [self.layer addSublayer:_boxLayer];
        
        _skeletonLayer = [CAShapeLayer layer];
        _skeletonLayer.strokeColor = [UIColor redColor].CGColor;
        _skeletonLayer.fillColor = nil;
        _skeletonLayer.lineWidth = 1.5;
        [self.layer addSublayer:_skeletonLayer];
        
        _fovLayer = [CAShapeLayer layer];
        _fovLayer.strokeColor = [UIColor yellowColor].CGColor;
        _fovLayer.fillColor = nil;
        _fovLayer.lineWidth = 1.0;
        [self.layer addSublayer:_fovLayer];
        
        NSLog(@"[ESP_View] CAShapeLayers created");
    
    _espEnabled = YES;  // ESP включен по умолчанию
    _showBoxes = YES;
    _showSkeleton = YES;
    _showHitbox = NO;
    _showRain = NO;
    _isRainGlowEnabled = NO;
    _showSnapline = NO;
    _showWeaponESP = NO;
    
    // Footstep Ripple - DISABLED
    _showFootsteps = NO;
    
    // Hit marker
    _showHitMarker = YES;
    
    _weaponESPMode = 1; // Default: Icon only
    _weaponHueValue = 0.0;
    _weaponBrightnessValue = 1.0;
    _nameHueValue = 0.0; // Default: red
    _skeletonHueValue = 0.0; // Default: red
    _skeletonBrightnessValue = 1.0;
    _boxGradientTopHue = 0.0;
    _boxGradientTopBrightness = 1.0;
    _boxGradientBottomHue = 0.6;
    _boxGradientBottomBrightness = 1.0;
    
    // Load weapon icon font
    UIFont *weaponIconFont = [UIFont fontWithName:@"WeaponIcons" size:28.0];
    if (!weaponIconFont) {
        NSLog(@"[ESP] Warning: WeaponIcons font not loaded, using system font");
    }
    _showPlayerNames = NO;
    _showHealth = NO;
    _showArmorBar = NO;
    _boxBrightnessValue = 1.0;  // По умолчанию яркий (было 0.0 - чёрный)
    _boxHueValue = 0.0;  // Красный по умолчанию
    _boxStyle = 0;
    _triggerbotEnabled = YES;
    _triggerbotFov = 5.0;  // Default: 5 pixels (1-10 range)
    _triggerbotDelay = 50;
    _triggerbotVisibleCheck = YES;  // Включена проверка видимости по умолчанию
    _triggerbotDrawFov = NO;
    _triggerbotFovCheck = YES;  // Default: check FOV
    
    // Aimbot defaults - ВСЕГДА ВКЛЮЧЕН
    _aimbotEnabled = YES;  // Включен по умолчанию
    _aimbotFov = 50.0;     // Уменьшенный FOV для точности
    _aimbotFovCheck = YES;
    _aimbotDrawFov = YES;  // FOV всегда рисуется
    _aimbotAutoFire = NO;  // Auto fire выключен по умолчанию
    _aimbotSmooth = 0.0;   // Default: instant aim (0 = no smoothing)
    _aimbotHitboxType = 0;
    _aimbotVisibleCheck = YES;
    _aimbotDebugLog = NO;
    
    // Smart Target defaults
    _showSmartTarget = YES;  // Включен по умолчанию
    _smartTargetFov = 80.0;
    _smartTargetVisibleCheck = YES;
    _smartTargetShowLine = YES;
    _smartTargetNearestBone = NO;
    
    _lastUpdateTime = CACurrentMediaTime();

    // Sync settings to renderer
    // [self syncSettingsToRenderer] // REMOVED;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(espSettingsChanged:)
                                                 name:kESPSettingsChangedNotification
                                               object:nil];
    
    NSLog(@"[ESP_View] ===== INIT COMPLETED SUCCESSFULLY =====");
    NSLog(@"[ESP_View] ESP Enabled: %@", _espEnabled ? @"YES" : @"NO");
    NSLog(@"[ESP_View] Show Boxes: %@", _showBoxes ? @"YES" : @"NO");
    
    // Start update timer (60 FPS)
    [NSTimer scheduledTimerWithTimeInterval:1.0/60.0
                                     target:self
                                   selector:@selector(update_data)
                                   userInfo:nil
                                    repeats:YES];
    NSLog(@"[ESP_View] Update timer started (60 FPS)");
    }
    
    return self;
}

- (void)espSettingsChanged:(NSNotification *)note
{
    NSDictionary *info = note.userInfo;
    if (!info) return;
    if (!info) return;
    
    // Главный переключатель ESP
    if (info[@"espEnabled"]) {
        self.espEnabled = [info[@"espEnabled"] boolValue];
    }
    
    if (info[@"showBoxes"])      self.showBoxes = [info[@"showBoxes"] boolValue];
    if (info[@"showHealth"])     self.showHealth = [info[@"showHealth"] boolValue];
    if (info[@"showArmorBar"])   self.showArmorBar = [info[@"showArmorBar"] boolValue];
    if (info[@"showSkeleton"])   self.showSkeleton = [info[@"showSkeleton"] boolValue];
    if (info[@"showHitbox"])     self.showHitbox = [info[@"showHitbox"] boolValue];
    if (info[@"showWireframeHands"]) self.showWireframeHands = [info[@"showWireframeHands"] boolValue];
    if (info[@"wireframeHandsStyle"]) self.wireframeHandsStyle = [info[@"wireframeHandsStyle"] integerValue];
    if (info[@"triggerbotEnabled"]) self.triggerbotEnabled = [info[@"triggerbotEnabled"] boolValue];
    if (info[@"triggerbotFov"]) self.triggerbotFov = [info[@"triggerbotFov"] doubleValue];
    if (info[@"triggerbotDelay"]) self.triggerbotDelay = [info[@"triggerbotDelay"] integerValue];
    if (info[@"triggerbotVisibleCheck"]) self.triggerbotVisibleCheck = [info[@"triggerbotVisibleCheck"] boolValue];
    if (info[@"triggerbotDrawFov"]) self.triggerbotDrawFov = [info[@"triggerbotDrawFov"] boolValue];
    if (info[@"triggerbotFovCheck"]) self.triggerbotFovCheck = [info[@"triggerbotFovCheck"] boolValue];
    
    // Aimbot settings
    if (info[@"aimbotEnabled"])      self.aimbotEnabled = [info[@"aimbotEnabled"] boolValue];
    if (info[@"aimbotFov"])          self.aimbotFov = [info[@"aimbotFov"] doubleValue];
    if (info[@"aimbotFovCheck"])     self.aimbotFovCheck = [info[@"aimbotFovCheck"] boolValue];
    if (info[@"aimbotDrawFov"])      self.aimbotDrawFov = [info[@"aimbotDrawFov"] boolValue];
    if (info[@"aimbotSmooth"])       self.aimbotSmooth = [info[@"aimbotSmooth"] doubleValue];
    if (info[@"aimbotHitboxType"])   self.aimbotHitboxType = [info[@"aimbotHitboxType"] integerValue];
    if (info[@"aimbotAutoFire"])     self.aimbotAutoFire = [info[@"aimbotAutoFire"] boolValue];
    if (info[@"aimbotVisibleCheck"]) self.aimbotVisibleCheck = [info[@"aimbotVisibleCheck"] boolValue];
    if (info[@"aimbotDebugLog"])     self.aimbotDebugLog = [info[@"aimbotDebugLog"] boolValue];
    
    // Smart Target settings
    if (info[@"showSmartTarget"])         self.showSmartTarget = [info[@"showSmartTarget"] boolValue];
    if (info[@"smartTargetFov"])          self.smartTargetFov = [info[@"smartTargetFov"] doubleValue];
    if (info[@"smartTargetVisibleCheck"]) self.smartTargetVisibleCheck = [info[@"smartTargetVisibleCheck"] boolValue];
    if (info[@"smartTargetShowLine"])     self.smartTargetShowLine = [info[@"smartTargetShowLine"] boolValue];
    if (info[@"smartTargetNearestBone"])  self.smartTargetNearestBone = [info[@"smartTargetNearestBone"] boolValue];
    
    if (info[@"showRain"])       self.showRain = [info[@"showRain"] boolValue];
    if (info[@"isRainGlowEnabled"]) self.isRainGlowEnabled = [info[@"isRainGlowEnabled"] boolValue];
    
    // Rain settings
    if (info[@"rainEnabled"]) {
        BOOL enabled = [info[@"rainEnabled"] boolValue];
        self.showRain = enabled;
        ESPRain_SetEnabled(enabled);
    }
    if (info[@"rainColorHue"]) {
        g_rainColorHue = [info[@"rainColorHue"] doubleValue];
    }
    
    // Bullet Tracer settings
    if (info[@"bulletTracerEnabled"]) {
        BOOL enabled = [info[@"bulletTracerEnabled"] boolValue];
        ESPBulletTracer_SetEnabled(enabled);
    }
    if (info[@"bulletTracerColorHue"]) {
        g_bulletTracerColorHue = [info[@"bulletTracerColorHue"] doubleValue];
    }
    
    // HitSound settings
    if (info[@"hitSoundEnabled"]) {
        BOOL enabled = [info[@"hitSoundEnabled"] boolValue];
        HitSound_SetEnabled(enabled);
    }
    if (info[@"hitSoundType"]) {
        NSInteger type = [info[@"hitSoundType"] integerValue];
        HitSound_SetType(type);
    }
    
    // KillSound settings
    if (info[@"killSoundEnabled"]) {
        BOOL enabled = [info[@"killSoundEnabled"] boolValue];
        KillSound_SetEnabled(enabled);
    }
    if (info[@"killSoundType"]) {
        NSInteger type = [info[@"killSoundType"] integerValue];
        KillSound_SetType(type);
    }
    
    if (info[@"showSnapline"])   self.showSnapline = [info[@"showSnapline"] boolValue];
    if (info[@"showPlayerNames"]) self.showPlayerNames = [info[@"showPlayerNames"] boolValue];
    if (info[@"showFootsteps"])  self.showFootsteps = [info[@"showFootsteps"] boolValue];
    if (info[@"showHitMarker"])  self.showHitMarker = [info[@"showHitMarker"] boolValue];
    
    // Box color settings
    if (info[@"boxBrightness"]) self.boxBrightnessValue = [info[@"boxBrightness"] doubleValue];
    if (info[@"boxBrightnessValue"]) self.boxBrightnessValue = [info[@"boxBrightnessValue"] doubleValue];
    if (info[@"boxHue"]) self.boxHueValue = [info[@"boxHue"] doubleValue];
    if (info[@"boxHueValue"]) self.boxHueValue = [info[@"boxHueValue"] doubleValue];
    
    if (info[@"boxStyle"])      self.boxStyle = [info[@"boxStyle"] integerValue];
    if (info[@"boxFillStyle"])  self.boxFillStyle = [info[@"boxFillStyle"] integerValue];
    if (info[@"isHealthGlowEnabled"]) self.isHealthGlowEnabled = [info[@"isHealthGlowEnabled"] boolValue];
    if (info[@"isNameGlowEnabled"]) self.isNameGlowEnabled = [info[@"isNameGlowEnabled"] boolValue];
    if (info[@"isBoxGlowEnabled"]) self.isBoxGlowEnabled = [info[@"isBoxGlowEnabled"] boolValue];
    if (info[@"isSkeletonGlowEnabled"]) self.isSkeletonGlowEnabled = [info[@"isSkeletonGlowEnabled"] boolValue];
    if (info[@"showWeaponESP"]) self.showWeaponESP = [info[@"showWeaponESP"] boolValue];
    if (info[@"weaponESPMode"]) self.weaponESPMode = [info[@"weaponESPMode"] integerValue];
    if (info[@"weaponHueValue"]) self.weaponHueValue = [info[@"weaponHueValue"] doubleValue];
    if (info[@"weaponBrightnessValue"]) self.weaponBrightnessValue = [info[@"weaponBrightnessValue"] doubleValue];
    if (info[@"nameHueValue"]) self.nameHueValue = [info[@"nameHueValue"] doubleValue];
    if (info[@"skeletonHueValue"]) self.skeletonHueValue = [info[@"skeletonHueValue"] doubleValue];
    if (info[@"skeletonBrightnessValue"]) self.skeletonBrightnessValue = [info[@"skeletonBrightnessValue"] doubleValue];
    if (info[@"boxGradientTopHue"]) self.boxGradientTopHue = [info[@"boxGradientTopHue"] doubleValue];
    if (info[@"boxGradientTopBrightness"]) self.boxGradientTopBrightness = [info[@"boxGradientTopBrightness"] doubleValue];
    if (info[@"boxGradientBottomHue"]) self.boxGradientBottomHue = [info[@"boxGradientBottomHue"] doubleValue];
    if (info[@"boxGradientBottomBrightness"]) self.boxGradientBottomBrightness = [info[@"boxGradientBottomBrightness"] doubleValue];
    
    // Sync to renderer
    // [self syncSettingsToRenderer] // REMOVED;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    if (self.superview)
        self.frame = self.superview.bounds;
    // MTKView handles its own layout
}

- (void)setBoxes:(NSArray<NSValue *> *)boxes
{
    _boxesData = [boxes copy];
    
    // Render boxes using CAShapeLayer
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (NSValue *val in boxes) {
        ESPSkeletonSegment seg;
        [val getValue:&seg];
        [path moveToPoint:seg.a];
        [path addLineToPoint:seg.b];
    }
    _boxLayer.path = path.CGPath;
}

- (void)setBox3DSegments:(NSArray<NSValue *> *)segments
{
    // Box3D segments are also passed as boxes (they're line segments)
    [self setBoxes:segments];
}

- (void)setSkeletonLines:(NSArray<NSValue *> *)segments
{
    _skeletonLinesData = [segments copy];
    
    // Render skeleton using CAShapeLayer
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (NSValue *val in segments) {
        ESPSkeletonSegment seg;
        [val getValue:&seg];
        [path moveToPoint:seg.a];
        [path addLineToPoint:seg.b];
    }
    _skeletonLayer.path = path.CGPath;
}

- (void)setHitboxLines:(NSArray<NSValue *> *)segments
{
    _hitboxLinesData = [segments copy];
    // [self.renderer setHitboxLines:segments];
}

- (void)setRainLines:(NSArray<NSValue *> *)segments
{
    _rainLinesData = [segments copy];
    // [self.renderer setRainLines:segments];
}

- (void)setTracerSegments:(NSArray<NSValue *> *)segments
{
    _tracerSegmentsData = [segments copy];
    // [self.renderer setTracerSegments:segments];
}

- (void)setTriggerbotFovSegments:(NSArray<NSValue *> *)segments
{
    _triggerbotFovSegmentsData = [segments copy];
    // [self.renderer setTriggerbotFovSegments:segments];
}

- (void)setAimbotFovSegments:(NSArray<NSValue *> *)segments
{
    _aimbotFovSegmentsData = [segments copy];
    
    // Render FOV circles using CAShapeLayer
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (NSValue *val in segments) {
        ESPSkeletonSegment seg;
        [val getValue:&seg];
        [path moveToPoint:seg.a];
        [path addLineToPoint:seg.b];
    }
    _fovLayer.path = path.CGPath;
}

- (void)setSmartTargetData:(NSArray *)highlight
                   circle:(NSArray *)circle
                     line:(NSArray *)line
                     zone:(int)zone
                  bonePos:(CGPoint)pos
{
    _smartHighlightData = [highlight copy];
    _smartCircleData = [circle copy];
    _smartLineData = [line copy];
    _smartCurrentZone = zone;
    _smartBonePos = pos;
    // TODO: Add to renderer when implemented
}

- (void)setPlayerNames:(NSArray<NSDictionary *> *)names
{
    // [self.renderer setPlayerNames:names];
}

- (void)setEnemyHealthbars:(NSArray *)infos
{
    // [self.renderer setEnemyHealthbars:infos];
}

- (void)setAimbotTargetVisible:(BOOL)visible
{
    _aimbotTargetVisible = visible;
}

- (void)updateEnemyHealthbars
{
    // DEPRECATED: Rendering now handled by ImGui
}

- (void)updatePlayerNames
{
    // DEPRECATED: Rendering now handled by ImGui
}

- (void)setWeaponIcons:(NSArray<NSDictionary *> *)icons
{
    // DEPRECATED: Rendering now handled by ImGui
}

- (void)createFillLayerForBox:(CGRect)boxRect
{
    // DEPRECATED: Not used with ImGui
}

- (void)updateBoxes
{
    // DEPRECATED: Rendering now handled by ImGui in drawInMTKView:
    // All drawing is done through ImGuiESPRenderer
}

#pragma mark - Data (Standoff2)

- (void)postDebugInfo:(NSString *)message
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:kESPDebugInfoNotification
                                                            object:nil
                                                          userInfo:@{@"message": message ?: @""}];
    });
}

- (void)clearESP
{
    _lastUpdateTime = CACurrentMediaTime();
    ESPBulletTracer_Clear();
    ESPGrenade_Clear();
    // sFootstepStates.clear();  // DISABLED
    __weak ESP_View *wself = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [wself setBoxes:@[]];
        [wself setSkeletonLines:@[]];
        [wself setHitboxLines:@[]];
        [wself setBox3DSegments:@[]];
        [wself setTracerSegments:@[]];
        [wself setEnemyHealthbars:@[]];
        // [wself.footstepView clearAll];  // DISABLED
    });
}

- (void)update_data
{
    CFTimeInterval now = CACurrentMediaTime();
    float deltaTime = (float)(now - _lastUpdateTime);
    _lastUpdateTime = now;

    CGSize screenSize = self.bounds.size;
    BOOL isLandscape = UIInterfaceOrientationIsLandscape([UIApplication sharedApplication].statusBarOrientation);
    CGFloat w2sW = isLandscape ? screenSize.height : screenSize.width;
    CGFloat w2sH = isLandscape ? screenSize.width : screenSize.height;

    pid_t pid = get_pid_by_name("Standoff2");
    if (pid == 0) {
        [self clearESP];
        [self postDebugInfo:@"No game"];
        return;
    }

    task_t task = get_task_by_pid(pid);
    if (!task) {
        [self clearESP];
        return;
    }

    mach_vm_address_t unityBase = get_image_base_address(task, "UnityFramework");
    if (!unityBase) {
        [self clearESP];
        return;
    }

    mach_vm_address_t typinfo = Read<mach_vm_address_t>(unityBase + 138168272, task);
    mach_vm_address_t lazysingleton = typinfo ? Read<mach_vm_address_t>(typinfo + 0x58, task) : 0;
    mach_vm_address_t statik = lazysingleton ? Read<mach_vm_address_t>(lazysingleton + 0xB8, task) : 0;
    mach_vm_address_t inst = statik ? Read<mach_vm_address_t>(statik + 0x0, task) : 0;
    mach_vm_address_t playersDictAddr = inst ? Read<mach_vm_address_t>(inst + 0x28, task) : 0;
    mach_vm_address_t localPlayer = inst ? Read<mach_vm_address_t>(inst + 0x70, task) : 0;

    if (!inst || !localPlayer) {
        ESPBulletTracer_Clear();
        [self clearESP];
        return;
    }

    BOOL localAlive = readHealthFromPhoton(task, localPlayer) > 0;
    uint8_t localTeam = Read<uint8_t>(localPlayer + 0x79, task);
    
    // Update HitSound and KillSound
    HitSound_Update(localPlayer, task);
    KillSound_Update(localPlayer, task);  // Нужны оба аргумента!

    // Get camera - try local player first, then spectate off teammates
    mach_vm_address_t camera = 0;
    
    // Try to get camera from local player (works when alive or spectating through teammate)
    mach_vm_address_t mainCameraHolder = Read<mach_vm_address_t>(localPlayer + 0xE0, task);
    if (mainCameraHolder) {
        camera = Read<mach_vm_address_t>(mainCameraHolder + 0x20, task);
    }
    
    // If no camera from local player, search in player dictionary (spectator mode)
    if (!camera && playersDictAddr) {
        using dict_t = Dictionary<int, mach_vm_address_t>;
        dict_t dict(task, (uintptr_t)playersDictAddr);
        int cnt = dict.get_Count();
        auto values = dict.get_Values();
        
        // Prefer alive teammates first
        for (int k = 0; k < cnt && !camera; k++) {
            mach_vm_address_t player = values[k];
            uint8_t team = Read<uint8_t>(player + 0x79, task);
            if (team != localTeam) continue;
            
            int health = readHealthFromPhoton(task, player);
            if (health <= 0) continue;
            
            mach_vm_address_t holder = Read<mach_vm_address_t>(player + 0xE0, task);
            if (holder) camera = Read<mach_vm_address_t>(holder + 0x20, task);
        }
        
        // Fallback: use any valid camera from dictionary
        for (int k = 0; k < cnt && !camera; k++) {
            mach_vm_address_t holder = Read<mach_vm_address_t>(values[k] + 0xE0, task);
            if (holder) camera = Read<mach_vm_address_t>(holder + 0x20, task);
        }
    }
    
    if (!camera) {
        [self clearESP];
        return;
    }

    // BULLET TRACERS - enabled
    ESPBulletTracer_Update(localPlayer, task, deltaTime);
    
    ESPGrenade_Update(task, unityBase, deltaTime);
    ESPRain_Update(localPlayer, camera, task, w2sW, w2sH, deltaTime);

    // Автоматический спектейт: продолжаем отрисовку ESP только если есть камера
    // Если мертв и нет камеры (не спектейшь) - не рисуем ESP
    if (!localAlive && !camera) {
        ESPBulletTracer_Clear();
        [self clearESP];
        return;
    }
    
    // Очищаем bullet tracers если мертв
    if (!localAlive) {
        ESPBulletTracer_Clear();
    }

    if (!playersDictAddr) return;

    using players_dict = Dictionary<int, mach_vm_address_t>;
    players_dict dict(task, (uintptr_t)playersDictAddr);
    int count = dict.get_Count();
    
    NSLog(@"[ESP] Player count in dictionary: %d", count);
    
    // Send to debug log view
    [[NSNotificationCenter defaultCenter] postNotificationName:@"DebugLogUpdate" 
                                                        object:nil 
                                                      userInfo:@{@"message": [NSString stringWithFormat:@"[ESP] Players: %d", count]}];
    
    if (count <= 0) return;

    auto values = dict.get_Values();
    NSMutableArray<NSValue *> *segments = [NSMutableArray array];
    NSMutableArray<NSValue *> *tracerSegments = [NSMutableArray array];
    NSMutableArray<NSValue *> *skeletonSegments = [NSMutableArray array];
    NSMutableArray<NSValue *> *hitboxSegments = [NSMutableArray array];
    NSMutableArray<NSValue *> *rainSegments = [NSMutableArray array];
    NSMutableArray *healthbarInfos = [NSMutableArray array];
    NSMutableArray *playerNamesInfos = [NSMutableArray array];
    NSMutableArray *weaponIconsInfos = [NSMutableArray array];
    NSMutableArray<NSValue *> *weaponInfo = [NSMutableArray array];
    NSMutableArray<NSValue *> *grenadeInfo = [NSMutableArray array];
    NSMutableArray<NSValue *> *droppedWeaponInfo = [NSMutableArray array];

    // BULLET TRACERS - enabled
    ESPBulletTracer_Render(camera, w2sW, w2sH, task, tracerSegments);
    
    ESPDroppedWeapon_Render(task, unityBase, camera, w2sW, w2sH, droppedWeaponInfo);
    ESPGrenade_Render(camera, w2sW, w2sH, task, grenadeInfo);
    ESPRain_Render(camera, task, w2sW, w2sH, rainSegments);

    BOOL aimbotTargetVisible = NO;
    
    if (self.aimbotEnabled && localAlive) {
        AimbotSettings aimSettings;
        aimSettings.enabled      = self.aimbotEnabled;
        aimSettings.fov          = self.aimbotFov;
        aimSettings.fovCheck     = self.aimbotFovCheck;
        aimSettings.drawFov      = self.aimbotDrawFov;
        aimSettings.smooth       = self.aimbotSmooth;
        aimSettings.hitboxType   = (int)self.aimbotHitboxType;
        aimSettings.visibleCheck = self.aimbotVisibleCheck;
        aimSettings.enableDebugLog = self.aimbotDebugLog;
        
        // Auto Fire - управляется через UI
        aimSettings.autoFire          = self.aimbotAutoFire;  // Управляется кнопкой AutoFire
        aimSettings.autoFireThreshold = 10.0f;  // 10px от цели = стреляем
        aimSettings.autoFireDelayMs   = 30;     // 30ms пауза между очередями
        
        bool targetVisible = false;
        AimbotResult aimResult = Aimbot_Update(aimSettings, localPlayer, playersDictAddr, localTeam,
                                               task, camera, w2sW, w2sH, &targetVisible);
        aimbotTargetVisible = targetVisible;
        
        // Если аимбот сам стреляет — триггербот не нужен
        // (чтобы не конфликтовали два writer'а в GunController)
    }
    
    // Smart Target System
    NSMutableArray *smartHL = [NSMutableArray array];
    NSMutableArray *smartCircle = [NSMutableArray array];
    NSMutableArray *smartLine = [NSMutableArray array];
    int smartZone = -1;
    CGPoint smartBonePos = CGPointMake(-1e6f, -1e6f);
    
    if (self.showSmartTarget && localAlive) {
        SmartTargetResult stResult = ESPSmartTarget_Update(playersDictAddr, localTeam, task, camera,
                                                          w2sW, w2sH,
                                                          self.smartTargetFov,
                                                          self.smartTargetVisibleCheck,
                                                          (int)self.aimbotHitboxType,  // Pass target type from menu
                                                          smartHL, smartCircle, smartLine);
        if (stResult.hasTarget) {
            smartZone = stResult.targetBoneZone;
            smartBonePos = stResult.boneScreenPos;
            
            // ── Nearest Bone Aimbot ──
            // Если включён — подменяем hitbox аимбота на ту кость,
            // которая ближе всего к прицелу
            if (self.smartTargetNearestBone && self.aimbotEnabled) {
                // stResult.boneOffset = оффсет ближайшей кости в BipedMap
                // Конвертируем в hitboxType для аимбота:
                //   0x20 = head(0), 0x28 = neck(1), 0x30/0x38 = chest(2), 0x88 = body(3)
                switch (stResult.boneOffset) {
                    case 0x20: self.aimbotHitboxType = 0; break;  // Head
                    case 0x28: self.aimbotHitboxType = 1; break;  // Neck
                    case 0x30:
                    case 0x38:
                    case 0x40: self.aimbotHitboxType = 2; break;  // Chest
                    default:   self.aimbotHitboxType = 3; break;  // Body/limbs → hip
                }
            }
        }
    }
    
    // Triggerbot: один вызов, сам перебирает врагов и управляет стрельбой
    if (self.triggerbotEnabled && !self.aimbotEnabled && localAlive) {
        TriggerbotSettings tbSettings;
        tbSettings.enabled      = self.triggerbotEnabled;
        tbSettings.fov          = self.triggerbotFov;
        tbSettings.delayMs      = self.triggerbotDelay;
        tbSettings.visibleCheck = self.triggerbotVisibleCheck;
        tbSettings.drawFov      = self.triggerbotDrawFov;
        tbSettings.fovCheck     = self.triggerbotFovCheck;
        
        Triggerbot_Update(tbSettings, localPlayer, playersDictAddr, localTeam,
                         task, camera, w2sW, w2sH);
    }
    if (!localAlive) {
        Aimbot_Reset();
        Triggerbot_Reset();
    }
    
    // Update dead players fade animation
    NSTimeInterval currentTime = CACurrentMediaTime();
    for (auto it = g_deadPlayers.begin(); it != g_deadPlayers.end(); ) {
        NSTimeInterval elapsed = currentTime - it->deathTime;
        if (elapsed >= kFadeOutDuration) {
            it = g_deadPlayers.erase(it);
        } else {
            it->fadeAlpha = 1.0f - (CGFloat)(elapsed / kFadeOutDuration);
            ++it;
        }
    }
    
    for (int i = 0; i < count; i++) {
        mach_vm_address_t playerAddr = values[i];
        
        // Исключаем локального игрока (чтобы filled боксы не перекрывали экран)
        if (playerAddr == localPlayer) continue;
        
        uint8_t playerTeam = Read<uint8_t>(playerAddr + 0x79, task);
        
        if (playerTeam == localTeam) continue;

        // Check if player is dead (health <= 0) and handle fade out
        int health = readHealthFromPhoton(task, playerAddr);
        CGFloat fadeAlpha = 1.0f;
        bool isDead = false;
        
        if (health <= 0) {
            isDead = true;
            // Check if already in dead players list
            bool found = false;
            for (auto &dp : g_deadPlayers) {
                if (dp.playerAddr == playerAddr) {
                    fadeAlpha = dp.fadeAlpha;
                    found = true;
                    break;
                }
            }
            
            // Add to dead players if not already there
            if (!found) {
                DeadPlayerInfo dpi;
                dpi.playerAddr = playerAddr;
                dpi.deathTime = currentTime;
                dpi.fadeAlpha = 1.0f;
                g_deadPlayers.push_back(dpi);
                fadeAlpha = 1.0f;
            }
            
            // Skip rendering if fade is complete
            if (fadeAlpha <= 0.01f) continue;
            
            // For boxes, skeleton, and names: skip rendering for dead players
            // (only HP bars will fade out smoothly)
            // This is because boxes/skeleton use CAShapeLayer which combines all players
        }

        // Skip boxes, skeleton, hitbox, names for dead players (only HP bars fade)
        if (!isDead) {
            if (self.showBoxes) {
            switch (self.boxStyle) {
                case 0:  // 2D Box
                    ESP2DBox_Add(playerAddr, task, camera, w2sW, w2sH, (int)self.boxFillStyle, self.boxHueValue, self.boxBrightnessValue, 
                                self.boxGradientTopHue, self.boxGradientTopBrightness, self.boxGradientBottomHue, self.boxGradientBottomBrightness, segments);
                    break;
                case 1:  // 3D Full Box
                    ESPBox3D_Add(playerAddr, task, camera, w2sW, w2sH, (int)self.boxFillStyle, self.boxHueValue, self.boxBrightnessValue, 
                                self.boxGradientTopHue, self.boxGradientTopBrightness, self.boxGradientBottomHue, self.boxGradientBottomBrightness, segments);
                    break;
                case 2:  // 3D Corner Box
                    ESPCorner3D_Add(playerAddr, task, camera, w2sW, w2sH, (int)self.boxFillStyle, self.boxHueValue, self.boxBrightnessValue, 
                                   self.boxGradientTopHue, self.boxGradientTopBrightness, self.boxGradientBottomHue, self.boxGradientBottomBrightness, segments);
                    break;
                case 3:  // 2D Corner Box
                    ESP2DCorner_Add(playerAddr, task, camera, w2sW, w2sH, (int)self.boxFillStyle, self.boxHueValue, self.boxBrightnessValue, 
                                   self.boxGradientTopHue, self.boxGradientTopBrightness, self.boxGradientBottomHue, self.boxGradientBottomBrightness, segments);
                    break;
                default:
                    ESP2DBox_Add(playerAddr, task, camera, w2sW, w2sH, (int)self.boxFillStyle, self.boxHueValue, self.boxBrightnessValue, 
                                self.boxGradientTopHue, self.boxGradientTopBrightness, self.boxGradientBottomHue, self.boxGradientBottomBrightness, segments);
                    break;
            }
        }
        if (self.showPlayerNames)
            ESPPlayerName_Add(playerAddr, task, camera, w2sW, w2sH, playerNamesInfos);
        if (self.showWeaponESP)
            ESPWeaponIcon_Add(playerAddr, task, camera, w2sW, w2sH, (int)self.weaponESPMode, self.weaponHueValue, self.weaponBrightnessValue, weaponIconsInfos);
        if (self.showSkeleton)
            ESPSkeleton_Add(playerAddr, task, camera, w2sW, w2sH, skeletonSegments);
        if (self.showHitbox)
            ESPHitbox_Add(playerAddr, task, camera, w2sW, w2sH, hitboxSegments);
        ESPWeapon_Add(playerAddr, task, camera, w2sW, w2sH, weaponInfo);
        
        // ── Footstep Ripple ──────────────────────────────
        if (self.showFootsteps) {
            // Читаем позицию бёдер (hip bone = 0x88 в bipedmap)
            static const uint32_t kCharView  = 0x48;
            static const uint32_t kBipedmap  = 0x48;
            static const uint32_t kHipBone   = 0x88;
            
            mach_vm_address_t view = Read<mach_vm_address_t>(playerAddr + kCharView, task);
            if (view) {
                mach_vm_address_t bm = Read<mach_vm_address_t>(view + kBipedmap, task);
                if (bm) {
                    // Позиция тазовой кости в мировых координатах
                    mach_vm_address_t hipTransform = Read<mach_vm_address_t>(bm + kHipBone, task);
                    if (hipTransform) {
                        Vector3 hipPos = get_position_by_transform(hipTransform, task);
                        if (hipPos.x == 0.0f && hipPos.y == 0.0f && hipPos.z == 0.0f) {
                            mach_vm_address_t position_ptr = Read<mach_vm_address_t>(hipTransform + 0xB0, task);
                            if (position_ptr)
                                hipPos = Read<Vector3>(position_ptr + 0x44, task);
                        }
                        
                        if (hipPos.x != 0.0f || hipPos.y != 0.0f || hipPos.z != 0.0f) {
                            CFTimeInterval now = CACurrentMediaTime();
                            // FOOTSTEP CODE DISABLED
                            /*
                            FootstepState &fs = sFootstepStates[playerAddr];
                            
                            float dx = hipPos.x - fs.lastX;
                            float dz = hipPos.z - fs.lastZ; // горизонтальное движение
                            float moveDist = sqrtf(dx*dx + dz*dz);
                            
                            // Порог движения: >0.08 world units, cooldown 0.28s
                            if (moveDist > 0.08f && (now - fs.lastEmitTime) > 0.28) {
                                // Проецируем позицию ног на экран
                                // Слегка опускаем hip вниз для имитации ног
                                Vector3 feetPos = { hipPos.x, hipPos.y - 0.5f, hipPos.z };
                                Vector3 scr = WorldToScreen(feetPos, camera, w2sW, w2sH, task);
                                
                                if (scr.z > 0.9f) {
                                    CGPoint pt = CGPointMake(scr.x, scr.y);
                                    // Радиус волны масштабируем по дистанции (дальше — меньше)
                                    float distScale = fminf(1.0f, 400.0f / fmaxf(scr.z, 1.0f));
                                    dispatch_async(dispatch_get_main_queue(), ^{
                                        self.footstepView.maxRadius = 30.0f + distScale * 25.0f;
                                        [self.footstepView emitAtPoint:pt];
                                    });
                                }
                                fs.lastEmitTime = now;
                            }
                            
                            fs.lastX = hipPos.x;
                            fs.lastY = hipPos.y;
                            fs.lastZ = hipPos.z;
                            */
                        }
                    }
                }
            }
        }
        }  // End of if (!isDead)
        
        // HP bars always render (with fade for dead players)
        ESPHealthbar_Add(playerAddr, task, camera, w2sW, w2sH, fadeAlpha, healthbarInfos);
    }
    
    // Рисуем хитбоксы рук локального игрока (от первого лица)
    if (self.showWireframeHands && localPlayer) {
        ESPWireframeHands_Add(localPlayer, task, camera, w2sW, w2sH, hitboxSegments);
    }

    for (NSValue *val in weaponInfo) {
        ESPWeaponInfo info;
        [val getValue:&info];
        addMarkerAt(info.position, skeletonSegments);
    }
    for (NSValue *val in grenadeInfo) {
        ESPGrenadeInfo info;
        [val getValue:&info];
        addMarkerAt(info.position, skeletonSegments);
    }
    for (NSValue *val in droppedWeaponInfo) {
        ESPDroppedWeaponInfo info;
        [val getValue:&info];
        addMarkerAt(info.position, skeletonSegments);
    }
    
    // Генерируем FOV круг для триггербота (независимо от triggerbotEnabled)
    NSMutableArray *fovSegments = [NSMutableArray array];
    if (self.triggerbotDrawFov) {
        CGFloat centerX = w2sW / 2.0;
        CGFloat centerY = w2sH / 2.0;
        CGFloat radius = self.triggerbotFov;
        TriggerbotFOV_Draw(centerX, centerY, radius, fovSegments);
    }
    
    // Генерируем FOV круг для аимбота (независимо от aimbotEnabled)
    NSMutableArray *aimbotFovSegs = [NSMutableArray array];
    if (self.aimbotDrawFov) {
        CGFloat centerX = w2sW / 2.0;
        CGFloat centerY = w2sH / 2.0;
        CGFloat radius = self.aimbotFov;
        Aimbot_DrawFOV(centerX, centerY, radius, aimbotFovSegs);
    }
    
    // ── Hit Marker Hack ──
    if (self.showHitMarker && localPlayer) {
        // Найти HitMarkerView в HUD
        // Путь: LocalPlayer -> HUD -> HitMarkerView
        mach_vm_address_t hud = Read<mach_vm_address_t>(localPlayer + 0x1A8, task);  // HUD offset
        if (hud) {
            mach_vm_address_t hitMarkerView = Read<mach_vm_address_t>(hud + 0x38, task);  // HitMarkerView offset
            if (hitMarkerView) {
                // Включаем хит маркер принудительно
                Write<bool>(hitMarkerView + 0xA8, true, task);  // _showHitMarker = true
            }
        }
    }

    __weak ESP_View *wself = self;
    // СИНХРОННАЯ установка данных (без dispatch_async) - оба метода уже на main thread
    [wself setBoxes:segments];  // Pass segments to ImGui renderer (3D boxes are in segments array)
    [wself setSkeletonLines:skeletonSegments];
    [wself setHitboxLines:hitboxSegments];
    [wself setRainLines:rainSegments];
    [wself setTracerSegments:tracerSegments];
    [wself setTriggerbotFovSegments:fovSegments];
    [wself setAimbotFovSegments:aimbotFovSegs];
    [wself setAimbotTargetVisible:aimbotTargetVisible];
    [wself setEnemyHealthbars:healthbarInfos];
    [wself setPlayerNames:playerNamesInfos];
    [wself setWeaponIcons:weaponIconsInfos];
    [wself setSmartTargetData:smartHL circle:smartCircle line:smartLine zone:smartZone bonePos:smartBonePos];
}

@end
