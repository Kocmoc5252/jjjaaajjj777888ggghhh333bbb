//
//  ESPWeapon.mm
//

#import "ESPWeapon.h"
#import "esp.h"
#import "ESPPlayerPosition.h"
#import "../unity_api/unity.h"

void ESPWeapon_Add(mach_vm_address_t player_addr, task_t task,
                   mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                   NSMutableArray *outWeaponInfo)
{
    if (!outWeaponInfo) return;

    Vector3 root;
    if (!ESPPlayerPosition_Get(player_addr, task, &root)) return;

    // WeaponryController (офсет 0x68)
    mach_vm_address_t weaponryController = Read<mach_vm_address_t>(player_addr + 0x68, task);
    if (!weaponryController) return;

    mach_vm_address_t weaponController = Read<mach_vm_address_t>(weaponryController + 0x98, task);
    if (!weaponController) return;

    mach_vm_address_t parameters = Read<mach_vm_address_t>(weaponController + 0xA0, task);
    if (!parameters) return;

    int weaponID = Read<int>(parameters + 0x18, task);

    Vector3 feetPos(root.x, root.y - 0.2f, root.z);
    Vector3 sc = WorldToScreen(feetPos, camera, w2sW, w2sH, task);
    if (sc.z < 0.9f) return;

    ESPWeaponInfo info;
    info.position = CGPointMake((CGFloat)sc.x, (CGFloat)sc.y + 25.0f);
    info.weaponID = weaponID;

    [outWeaponInfo addObject:[NSValue valueWithBytes:&info objCType:@encode(ESPWeaponInfo)]];
}
