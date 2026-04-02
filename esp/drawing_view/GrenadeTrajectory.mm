//
//  GrenadeTrajectory.mm
//  LitvinTap
//

#import "GrenadeTrajectory.h"
#import "../unity_api/unity.h"
#import <mach-o/dyld.h>

// TypeInfo addresses from script.json
#define GAME_CONTROLLER_TYPEINFO 0x83E0658  // 138148184

// Offsets
#define STATIC_FIELDS_OFFSET 0xB8  // Static fields in TypeInfo
#define GAMECONTROLLER_INSTANCE_OFFSET 0x8  // <DAEEGCDFHFCFCGG>k__BackingField
#define GAMECONTROLLER_SETTINGS_OFFSET 0xC0  // _settings field
#define GAMEMODESETTINGS_GRENADEPRACTICE_OFFSET 0x34  // _grenadePracticeType field

@implementation GrenadeTrajectory

+ (instancetype)sharedInstance {
    static GrenadeTrajectory *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (uint64_t)getIl2CppBaseAddress {
    // Get Il2Cpp base address
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) {
            return (uint64_t)_dyld_get_image_header(i);
        }
    }
    return 0;
}

- (void)setGrenadePracticeEnabled:(BOOL)enabled {
    @try {
        uint64_t il2cppBase = [self getIl2CppBaseAddress];
        if (il2cppBase == 0) return;
        
        uint64_t typeInfoAddr = il2cppBase + GAME_CONTROLLER_TYPEINFO;
        
        uint64_t staticFieldsPtr = 0;
        memcpy(&staticFieldsPtr, (void *)(typeInfoAddr + STATIC_FIELDS_OFFSET), sizeof(uint64_t));
        if (staticFieldsPtr == 0) return;
        
        uint64_t gameControllerInstance = 0;
        memcpy(&gameControllerInstance, (void *)(staticFieldsPtr + GAMECONTROLLER_INSTANCE_OFFSET), sizeof(uint64_t));
        if (gameControllerInstance == 0) return;
        
        uint64_t gameModeSettingsPtr = 0;
        memcpy(&gameModeSettingsPtr, (void *)(gameControllerInstance + GAMECONTROLLER_SETTINGS_OFFSET), sizeof(uint64_t));
        if (gameModeSettingsPtr == 0) return;
        
        uint8_t value = enabled ? 1 : 0;
        memcpy((void *)(gameModeSettingsPtr + GAMEMODESETTINGS_GRENADEPRACTICE_OFFSET), &value, sizeof(uint8_t));
        
    } @catch (NSException *exception) {
        // Silent fail
    }
}

- (BOOL)isGrenadePracticeEnabled {
    @try {
        uint64_t il2cppBase = [self getIl2CppBaseAddress];
        if (il2cppBase == 0) return NO;
        
        uint64_t typeInfoAddr = il2cppBase + GAME_CONTROLLER_TYPEINFO;
        
        uint64_t staticFieldsPtr = 0;
        memcpy(&staticFieldsPtr, (void *)(typeInfoAddr + STATIC_FIELDS_OFFSET), sizeof(uint64_t));
        if (staticFieldsPtr == 0) return NO;
        
        uint64_t gameControllerInstance = 0;
        memcpy(&gameControllerInstance, (void *)(staticFieldsPtr + GAMECONTROLLER_INSTANCE_OFFSET), sizeof(uint64_t));
        if (gameControllerInstance == 0) return NO;
        
        uint64_t gameModeSettingsPtr = 0;
        memcpy(&gameModeSettingsPtr, (void *)(gameControllerInstance + GAMECONTROLLER_SETTINGS_OFFSET), sizeof(uint64_t));
        if (gameModeSettingsPtr == 0) return NO;
        
        uint8_t value = 0;
        memcpy(&value, (void *)(gameModeSettingsPtr + GAMEMODESETTINGS_GRENADEPRACTICE_OFFSET), sizeof(uint8_t));
        
        return value != 0;
        
    } @catch (NSException *exception) {
        return NO;
    }
}

@end
