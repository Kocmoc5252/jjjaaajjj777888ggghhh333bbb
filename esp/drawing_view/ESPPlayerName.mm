//
//  ESPPlayerName.mm
//  Reads player nicknames from photon and displays them statically below the box
//

#import "ESPPlayerName.h"
#import "ESPPlayerPosition.h"
#import "../helpers/Vector3.h"
#include <string>

static const float kBoxHeight = 1.55f;
static const float kBoxHalfW = 0.28f;
static const float kNameGap = 12.0f;  // Gap below healthbar

// Read player name from Photon
// PlayerController + 0x158 -> PhotonPlayer
// PhotonPlayer + 0x20 -> game_string (name)
static std::string readNameFromPhoton(task_t task, mach_vm_address_t playerAddr)
{
    if (!playerAddr || !task) return "Enemy";
    
    try {
        // Read PhotonPlayer pointer from PlayerController + 0x158
        mach_vm_address_t photonPlayer = Read<mach_vm_address_t>(playerAddr + 0x158, task);
        if (!photonPlayer) return "Enemy";
        
        // Read game_string pointer from PhotonPlayer + 0x20
        mach_vm_address_t nameStringPtr = Read<mach_vm_address_t>(photonPlayer + 0x20, task);
        if (!nameStringPtr) return "Enemy";
        
        // Read string length (first 4 bytes of game_string)
        int32_t length = Read<int32_t>(nameStringPtr + 0x10, task);
        
        // Validate length
        if (length <= 0 || length > 64) {
            return "Enemy";
        }
        
        std::string result;
        result.reserve(length * 3);  // Reserve more space for UTF-8
        
        // Read UTF-16 characters starting at offset 0x14
        for (int32_t i = 0; i < length; i++) {
            uint16_t wchar = Read<uint16_t>(nameStringPtr + 0x14 + (i * 2), task);
            
            if (wchar == 0) break;
            
            // Convert UTF-16 to UTF-8
            if (wchar < 0x80) {
                // ASCII (1 byte)
                result += (char)wchar;
            } else if (wchar < 0x800) {
                // 2 bytes
                result += (char)(0xC0 | (wchar >> 6));
                result += (char)(0x80 | (wchar & 0x3F));
            } else {
                // 3 bytes (covers Cyrillic, Chinese, etc.)
                result += (char)(0xE0 | (wchar >> 12));
                result += (char)(0x80 | ((wchar >> 6) & 0x3F));
                result += (char)(0x80 | (wchar & 0x3F));
            }
        }
        
        if (!result.empty()) {
            return result;
        }
    } catch (...) {
        // Silent fallback on any read error
    }
    
    return "Enemy";
}

void ESPPlayerName_Add(mach_vm_address_t player_addr, task_t task,
                       mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                       NSMutableArray *outNameInfos)
{
    if (w2sW < 10.0f || w2sH < 10.0f || !outNameInfos) return;

    Vector3 root;
    if (!ESPPlayerPosition_Get(player_addr, task, &root)) return;

    std::string playerName = readNameFromPhoton(task, player_addr);
    if (playerName.empty()) return;

    float cx = root.x, cz = root.z;
    float bottomY = root.y;
    float topY = root.y + kBoxHeight;
    float hw = kBoxHalfW;

    auto w2s = [&](Vector3 world) -> CGPoint {
        Vector3 sc = WorldToScreen(world, camera, w2sW, w2sH, task);
        if (sc.z < 0.9f) return CGPointMake(-1e6f, -1e6f);
        return CGPointMake((CGFloat)sc.x, (CGFloat)sc.y);
    };

    // Use top center of box for name position (static, always above box)
    CGPoint topCenter = w2s(Vector3(cx, topY, cz));
    if (topCenter.x < -1e5f) return;
    
    CGFloat centerX = topCenter.x;
    CGFloat centerY = topCenter.y - 8.0f;  // 8px от верха бокса (выше на 3px)
    CGFloat nameWidth = 80.0f;   // Увеличенная ширина для длинных ников
    CGFloat fontSize = 8.0f;     // Меньший размер шрифта (было 9.0)

    NSString *nameStr = [NSString stringWithUTF8String:playerName.c_str()];
    
    [outNameInfos addObject:@{
        @"name": nameStr,
        @"x": @(centerX),
        @"y": @(centerY),
        @"fontSize": @(fontSize),
        @"width": @(nameWidth)
    }];
}
