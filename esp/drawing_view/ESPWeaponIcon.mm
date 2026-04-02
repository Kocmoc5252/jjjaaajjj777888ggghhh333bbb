#import "ESPWeaponIcon.h"
#import "ESPPlayerPosition.h"
#import "../unity_api/unity.h"
#import "../helpers/Vector3.h"

// Get weapon icon character based on weapon name (from original Android code)
static NSString* GetWeaponIconChar(NSString *weaponName) {
    if (!weaponName || weaponName.length == 0) return nil;
    
    // Pistols
    if ([weaponName isEqualToString:@"G22"]) return @"D";
    if ([weaponName isEqualToString:@"USP"]) return @"G";
    if ([weaponName isEqualToString:@"P350"]) return @"F";
    if ([weaponName isEqualToString:@"Berettas"]) return @"B";
    if ([weaponName isEqualToString:@"TEC-9"]) return @"H";
    if ([weaponName isEqualToString:@"F/S"]) return @"C";
    if ([weaponName containsString:@"Desert Eagle"] || [weaponName containsString:@"Deagle"]) return @"A";
    if ([weaponName isEqualToString:@"Glock"]) return @"D";
    
    // Shotguns
    if ([weaponName isEqualToString:@"FabM"]) return @"e";
    if ([weaponName isEqualToString:@"SM1014"]) return @"b";
    if ([weaponName isEqualToString:@"SPAS"]) return @"e";
    
    // Heavy
    if ([weaponName isEqualToString:@"M60"]) return @"f";
    
    // SMGs
    if ([weaponName isEqualToString:@"MAC10"]) return @"K";
    if ([weaponName isEqualToString:@"UMP45"]) return @"L";
    if ([weaponName isEqualToString:@"MP5"]) return @"M";
    if ([weaponName isEqualToString:@"MP7"]) return @"N";
    if ([weaponName isEqualToString:@"P90"]) return @"P";
    if ([weaponName containsString:@"Uzi"] || [weaponName isEqualToString:@"UZI"]) return @"I";
    
    // Rifles
    if ([weaponName isEqualToString:@"FN FAL"]) return @"Q";
    if ([weaponName isEqualToString:@"FAMAS"]) return @"R";
    if ([weaponName isEqualToString:@"VAL"]) return @"W";
    if ([weaponName containsString:@"AK"] || [weaponName isEqualToString:@"AKR"]) return @"W";
    if ([weaponName containsString:@"M4"]) return @"S";
    if ([weaponName isEqualToString:@"M4A1"]) return @"T";
    if ([weaponName isEqualToString:@"AKR12"]) return @"V";
    if ([weaponName isEqualToString:@"M16"]) return @"U";
    
    // Snipers
    if ([weaponName isEqualToString:@"M40"] || [weaponName isEqualToString:@"Mallard"]) return @"a";
    if ([weaponName containsString:@"AWM"] || [weaponName containsString:@"AWP"]) return @"Z";
    if ([weaponName isEqualToString:@"M110"]) return @"Y";
    
    // Knives
    if ([weaponName isEqualToString:@"Knife"]) return @"[";
    if ([weaponName isEqualToString:@"M9 Bayonet"]) return @"5";
    if ([weaponName isEqualToString:@"Karambit"]) return @"4";
    if ([weaponName containsString:@"jKommando"] || [weaponName containsString:@"Stiletto"]) return @"0";
    if ([weaponName containsString:@"Butterfly"]) return @"8";
    if ([weaponName containsString:@"Flip Knife"]) return @"2";
    if ([weaponName containsString:@"Scorpion"]) return @"3";
    if ([weaponName containsString:@"Kunai"]) return @"6";
    if ([weaponName containsString:@"Dual Daggers"]) return @"9";
    if ([weaponName containsString:@"Mantis"]) return @"4";
    
    // Grenades
    if ([weaponName isEqualToString:@"Smoke"]) return @"k";
    if ([weaponName isEqualToString:@"Flash"]) return @"i";
    if ([weaponName isEqualToString:@"HE"]) return @"j";
    if ([weaponName isEqualToString:@"Molotov"]) return @"l";
    if ([weaponName isEqualToString:@"Incendiary"]) return @"n";
    if ([weaponName isEqualToString:@"Bomb"]) return @"o";
    
    return nil; // No icon for this weapon
}

void ESPWeaponIcon_Add(
    uint64_t playerAddr,
    task_t task,
    uint64_t camera,
    CGFloat w2sW,
    CGFloat w2sH,
    int mode, // 0 = Text, 1 = Icon, 2 = Both
    CGFloat weaponHue,
    CGFloat weaponBrightness,
    NSMutableArray *outSegments
) {
    if (!playerAddr || !camera || !outSegments) return;
    
    // Get weapon name - read Unity string manually
    uint64_t weaponryController = Read<uint64_t>(playerAddr + 0x88, task);
    if (!weaponryController) return;
    
    uint64_t weaponController = Read<uint64_t>(weaponryController + 0xA0, task);
    if (!weaponController) return;
    
    uint64_t weaponParameters = Read<uint64_t>(weaponController + 0xA0, task);
    if (!weaponParameters) return;
    
    uint64_t weaponNamePtr = Read<uint64_t>(weaponParameters + 0x10, task);
    if (!weaponNamePtr) return;
    
    // Read Unity string manually
    int32_t length = Read<int32_t>(weaponNamePtr + 0x10, task);
    if (length <= 0 || length > 64) return;
    
    NSMutableString *weaponName = [NSMutableString string];
    for (int32_t i = 0; i < length; i++) {
        uint16_t wchar = Read<uint16_t>(weaponNamePtr + 0x14 + (i * 2), task);
        if (wchar == 0) break;
        [weaponName appendFormat:@"%C", (unichar)wchar];
    }
    
    if (weaponName.length == 0) return;
    
    // Get player position for positioning below box
    Vector3 footPos;
    if (!ESPPlayerPosition_Get(playerAddr, task, &footPos)) return;
    footPos.y -= 0.3f; // Below feet (like healthbar distance from box)
    
    Vector3 screenPos = WorldToScreen(footPos, camera, w2sW, w2sH, task);
    
    // Check if on screen and in front
    if (screenPos.z <= 0.0f) return;
    if (screenPos.x < 0 || screenPos.x > w2sW) return;
    if (screenPos.y < 0 || screenPos.y > w2sH) return;
    
    // Mode 0: Text only
    if (mode == 0) {
        NSMutableDictionary *textInfo = [NSMutableDictionary dictionary];
        textInfo[@"isText"] = @YES;
        textInfo[@"isWeaponText"] = @YES;
        textInfo[@"text"] = weaponName;
        textInfo[@"x"] = @(screenPos.x);
        textInfo[@"y"] = @(screenPos.y);
        textInfo[@"fontSize"] = @(10.0f);
        textInfo[@"hue"] = @(weaponHue);
        textInfo[@"brightness"] = @(weaponBrightness);
        [outSegments addObject:textInfo];
    }
    // Mode 1: Icon only
    else if (mode == 1) {
        NSString *iconChar = GetWeaponIconChar(weaponName);
        if (!iconChar) return;
        
        NSMutableDictionary *iconInfo = [NSMutableDictionary dictionary];
        iconInfo[@"isWeaponIcon"] = @YES;
        iconInfo[@"text"] = iconChar;
        iconInfo[@"x"] = @(screenPos.x);
        iconInfo[@"y"] = @(screenPos.y);
        iconInfo[@"fontSize"] = @(24.0f);
        iconInfo[@"hue"] = @(weaponHue);
        iconInfo[@"brightness"] = @(weaponBrightness);
        [outSegments addObject:iconInfo];
    }
    // Mode 2: Both (icon above, text below)
    else if (mode == 2) {
        NSString *iconChar = GetWeaponIconChar(weaponName);
        if (iconChar) {
            // Icon
            NSMutableDictionary *iconInfo = [NSMutableDictionary dictionary];
            iconInfo[@"isWeaponIcon"] = @YES;
            iconInfo[@"text"] = iconChar;
            iconInfo[@"x"] = @(screenPos.x);
            iconInfo[@"y"] = @(screenPos.y - 8.0f); // Icon above
            iconInfo[@"fontSize"] = @(24.0f);
            iconInfo[@"hue"] = @(weaponHue);
            iconInfo[@"brightness"] = @(weaponBrightness);
            [outSegments addObject:iconInfo];
        }
        
        // Text below icon
        NSMutableDictionary *textInfo = [NSMutableDictionary dictionary];
        textInfo[@"isText"] = @YES;
        textInfo[@"isWeaponText"] = @YES;
        textInfo[@"text"] = weaponName;
        textInfo[@"x"] = @(screenPos.x);
        textInfo[@"y"] = @(screenPos.y + 8.0f); // Text below
        textInfo[@"fontSize"] = @(8.0f); // Smaller text
        textInfo[@"hue"] = @(weaponHue);
        textInfo[@"brightness"] = @(weaponBrightness);
        [outSegments addObject:textInfo];
    }
}
