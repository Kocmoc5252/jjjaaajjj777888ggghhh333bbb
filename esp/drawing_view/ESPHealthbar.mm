//
//  ESPHealthbar.mm
//  HP и Броня бары: HP справа вертикально, Броня снизу горизонтально
//

#import "ESPHealthbar.h"
#import "esp.h"
#import "ESPPlayerPosition.h"
#import "../unity_api/unity.h"
#import "../helpers/pid.h"
#import <map>

static const float kBoxHeight = 1.55f;
static const float kBoxHalfW = 0.28f;

static std::map<uintptr_t, float> g_animatedHealth;
static std::map<uintptr_t, float> g_animatedArmor;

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

static int readArmorFromPhoton(task_t task, mach_vm_address_t playerAddr)
{
    if (!playerAddr || !task) return 0;
    mach_vm_address_t photon = Read<mach_vm_address_t>(playerAddr + 0x158, task);
    if (!photon) return 0;
    mach_vm_address_t customProps = Read<mach_vm_address_t>(photon + 0x38, task);
    if (!customProps) return 0;

    using dict_t = Dictionary<mach_vm_address_t, mach_vm_address_t>;
    dict_t dict(task, (uintptr_t)customProps);
    auto r = dict.get_Remote();
    if (!r.entries || r.count <= 0) return 0;

    uintptr_t entriesAddr = (uintptr_t)r.entries;
    monoArray<dict_t::Entry> entries(task, entriesAddr);
    int cap = entries.get_Length();
    for (int i = 0; i < cap; ++i) {
        dict_t::Entry e = entries[i];
        if (e.hashCode < 0 || !e.key) continue;
        if (Read<int>(e.key + 0x10, task) != 5) continue;
        if (Read<uint16_t>(e.key + 0x14, task) != 'a') continue;
        if (Read<uint16_t>(e.key + 0x16, task) != 'r') continue;
        if (Read<uint16_t>(e.key + 0x18, task) != 'm') continue;
        if (Read<uint16_t>(e.key + 0x1A, task) != 'o') continue;
        if (Read<uint16_t>(e.key + 0x1C, task) != 'r') continue;
        if (!e.value) return 0;
        int armor = Read<int>(e.value + 0x10, task);
        return armor < 0 ? 0 : (armor > 100 ? 100 : armor);
    }
    return 0;
}

void ESPHealthbar_Add(mach_vm_address_t player_addr, task_t task,
                      mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                      CGFloat fadeAlpha,
                      NSMutableArray *outHealthbarInfos)
{
    if (w2sW < 10.0f || w2sH < 10.0f || !outHealthbarInfos) return;

    Vector3 root;
    if (!ESPPlayerPosition_Get(player_addr, task, &root)) return;

    int health = readHealthFromPhoton(task, player_addr);
    int armor = readArmorFromPhoton(task, player_addr);

    // Анимация HP
    float targetHealth = health / 100.0f;
    float *pAnimatedHealth = &g_animatedHealth[(uintptr_t)player_addr];
    *pAnimatedHealth += (targetHealth - *pAnimatedHealth) * 0.15f;
    int displayHealth = (int)(*pAnimatedHealth * 100.0f + 0.5f);
    if (displayHealth < 0) displayHealth = 0;
    if (displayHealth > 100) displayHealth = 100;

    // Анимация брони
    float targetArmor = armor / 100.0f;
    float *pAnimatedArmor = &g_animatedArmor[(uintptr_t)player_addr];
    *pAnimatedArmor += (targetArmor - *pAnimatedArmor) * 0.15f;
    int displayArmor = (int)(*pAnimatedArmor * 100.0f + 0.5f);
    if (displayArmor < 0) displayArmor = 0;
    if (displayArmor > 100) displayArmor = 100;

    float cx = root.x, cz = root.z;
    float bottomY = root.y;
    float topY = root.y + kBoxHeight;
    float hw = kBoxHalfW;

    auto w2s = [&](Vector3 world) -> CGPoint {
        Vector3 sc = WorldToScreen(world, camera, w2sW, w2sH, task);
        if (sc.z < 0.9f) return CGPointMake(-1e6f, -1e6f);
        return CGPointMake((CGFloat)sc.x, (CGFloat)sc.y);
    };

    // Project box corners to screen
    CGPoint bottomLeft = w2s(Vector3(cx - hw, bottomY, cz));
    CGPoint bottomRight = w2s(Vector3(cx + hw, bottomY, cz));
    CGPoint topLeft = w2s(Vector3(cx - hw, topY, cz));
    CGPoint topRight = w2s(Vector3(cx + hw, topY, cz));
    
    if (bottomLeft.x < -1e5f || bottomRight.x < -1e5f || topLeft.x < -1e5f || topRight.x < -1e5f) return;
    
    // Calculate bounding box
    CGFloat minX = fmin(fmin(bottomLeft.x, bottomRight.x), fmin(topLeft.x, topRight.x));
    CGFloat maxX = fmax(fmax(bottomLeft.x, bottomRight.x), fmax(topLeft.x, topRight.x));
    CGFloat minY = fmin(fmin(bottomLeft.y, bottomRight.y), fmin(topLeft.y, topRight.y));
    CGFloat maxY = fmax(fmax(bottomLeft.y, bottomRight.y), fmax(topLeft.y, topRight.y));
    
    // ФИКСИРОВАННАЯ ширина HP бара в world space (масштабируется с расстоянием как бокс)
    const float hpBarWorldWidth = 0.08f;  // 8см в мировых координатах
    // Проецируем две точки справа от бокса для вычисления ширины HP бара
    Vector3 hpLeftWorld = Vector3(cx + hw + 0.05f, topY, cz);
    Vector3 hpRightWorld = Vector3(cx + hw + 0.05f + hpBarWorldWidth, topY, cz);
    CGPoint hpBarLeftScreen = w2s(hpLeftWorld);
    CGPoint hpBarRightScreen = w2s(hpRightWorld);
    CGFloat hpBarWidth = fabs(hpBarRightScreen.x - hpBarLeftScreen.x);  // Ширина на экране
    CGFloat hpBarX = maxX + 4.0f;  // Отступ от бокса
    
    // ФИКСИРОВАННАЯ ширина брони бара в world space (не зависит от расстояния)
    // Используем ту же ширину что и бокс в world space
    const float armorBarWorldWidth = kBoxHalfW * 2.0f;  // Полная ширина бокса в метрах (0.56м)
    CGPoint armorLeft = w2s(Vector3(cx - kBoxHalfW, bottomY, cz));
    CGPoint armorRight = w2s(Vector3(cx + kBoxHalfW, bottomY, cz));
    CGFloat armorBarWidth = fabs(armorRight.x - armorLeft.x);  // Проецируем ширину на экран
    CGFloat armorBarHeight = 4.0f;
    CGFloat armorBarY = maxY + 3.0f;
    
    [outHealthbarInfos addObject:@{ 
        // HP бар (вертикальный справа)
        @"hpX": @(hpBarX), 
        @"hpMinY": @(minY), 
        @"hpMaxY": @(maxY),
        @"hpWidth": @(hpBarWidth),
        @"health": @(displayHealth),
        
        // Броня бар (горизонтальный снизу)
        @"armorMinX": @(minX),
        @"armorWidth": @(armorBarWidth),
        @"armorY": @(armorBarY),
        @"armorHeight": @(armorBarHeight),
        @"armor": @(displayArmor),
        
        // Fade alpha for death animation
        @"fadeAlpha": @(fadeAlpha)
    }];
}
