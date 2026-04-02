

#import "ESPPlayerPosition.h"
#import "../helpers/pid.h"
#import "../unity_api/unity.h"

#pragma mark - Public

int ESPPlayerPosition_Get(mach_vm_address_t player_addr, task_t task, Vector3 *outRoot)
{
    if (!player_addr || !task || !outRoot) return 0;
    outRoot->x = outRoot->y = outRoot->z = 0.0f;

    mach_vm_address_t movement_controller = Read<mach_vm_address_t>(player_addr + 0x98, task);
    if (movement_controller) {
        mach_vm_address_t translation_transform = Read<mach_vm_address_t>(movement_controller + 0xB0, task);
        if (translation_transform) {
            *outRoot = get_position_by_transform(translation_transform, task);
            if (outRoot->x == 0.0f && outRoot->y == 0.0f && outRoot->z == 0.0f)
                *outRoot = Read<Vector3>(translation_transform + 0x44, task);
        }
    }
    if (outRoot->x == 0.0f && outRoot->y == 0.0f && outRoot->z == 0.0f) {
        mach_vm_address_t player_transform = Read<mach_vm_address_t>(player_addr + 0xF8, task);
        if (player_transform) *outRoot = get_position_by_transform(player_transform, task);
    }
    if (outRoot->x == 0.0f && outRoot->y == 0.0f && outRoot->z == 0.0f && movement_controller) {
        mach_vm_address_t char_transform = Read<mach_vm_address_t>(movement_controller + 0xC0, task);
        if (char_transform) *outRoot = get_position_by_transform(char_transform, task);
    }
    return (outRoot->x != 0.0f || outRoot->y != 0.0f || outRoot->z != 0.0f) ? 1 : 0;
}
