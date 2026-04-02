
#import "ESPSkeleton.h"
#import "esp.h"
#import "../unity_api/unity.h"
#import "../helpers/pid.h"

// c_player_controller::biped_map: view = player+0x48, write(view+0x30,true), bipedmap = view+0x48
static const uint32_t kViewOffset     = 0x48;
static const uint32_t kBipedmapOffset = 0x48;

typedef NS_ENUM(int, Bip) {
    Bip_Head = 0,
    Bip_Neck = 1,
    Bip_Spine1 = 2,
    Bip_Spine2 = 3,
    Bip_LeftUpperarm = 4,
    Bip_LeftForearm = 5,
    Bip_LeftHand = 6,
    Bip_LeftShoulder = 7,
    Bip_RightShoulder = 8,
    Bip_RightUpperarm = 9,
    Bip_RightForearm = 10,
    Bip_RightHand = 11,
    Bip_Hip = 12,
    Bip_LeftUpLeg = 13,
    Bip_LeftLeg = 14,
    Bip_LeftFoot = 15,
    Bip_RightUpLeg = 16,
    Bip_RightLeg = 17,
    Bip_RightFoot = 18,
};

static mach_vm_address_t GetBone(mach_vm_address_t bipedMap, int bone, task_t task)
{
    if (!bipedMap) return 0;
    uint32_t offset = 0;
    switch (bone) {
        case Bip_Head:          offset = 0x20;  break;
        case Bip_Neck:          offset = 0x28;  break;
        case Bip_Spine1:        offset = 0x38;  break;
        case Bip_Spine2:        offset = 0x40;  break;
        case Bip_LeftShoulder:  offset = 0x48;  break;
        case Bip_LeftUpperarm:  offset = 0x50;  break;
        case Bip_LeftForearm:   offset = 0x58;  break;
        case Bip_LeftHand:      offset = 0x60;  break;
        case Bip_RightShoulder: offset = 0x68;  break;
        case Bip_RightUpperarm: offset = 0x70;  break;
        case Bip_RightForearm:  offset = 0x78;  break;
        case Bip_RightHand:     offset = 0x80;  break;
        case Bip_Hip:           offset = 0x88;  break;
        case Bip_LeftUpLeg:     offset = 0x90;  break;
        case Bip_LeftLeg:       offset = 0x98;  break;
        case Bip_LeftFoot:      offset = 0xA0;  break;
        case Bip_RightUpLeg:    offset = 0xB0;  break;
        case Bip_RightLeg:      offset = 0xB8;  break;
        case Bip_RightFoot:     offset = 0xC0;  break;
        default: return 0;
    }
    return Read<mach_vm_address_t>(bipedMap + offset, task);
}

static Vector3 get_position(mach_vm_address_t boneTransform, task_t task)
{
    if (!boneTransform) return Vector3{0, 0, 0};
    Vector3 pos = get_position_by_transform(boneTransform, task);
    if (pos.x == 0.0f && pos.y == 0.0f && pos.z == 0.0f) {
        mach_vm_address_t position_ptr = Read<mach_vm_address_t>(boneTransform + 0xB0, task);
        if (position_ptr)
            pos = Read<Vector3>(position_ptr + 0x44, task);
    }
    return pos;
}

static void ConnectBones(Vector3 bone1, Vector3 bone2, mach_vm_address_t camera,
                         CGFloat w2sW, CGFloat w2sH, task_t task, NSMutableArray *outSegments)
{
    if (!outSegments) return;
    Vector3 w2s1 = WorldToScreen(bone1, camera, w2sW, w2sH, task);
    if (w2s1.z <= 0.0f) return;
    Vector3 w2s2 = WorldToScreen(bone2, camera, w2sW, w2sH, task);
    if (w2s2.z <= 0.0f) return;
    
    ESPSkeletonSegment seg = {
        CGPointMake((CGFloat)w2s1.x, (CGFloat)w2s1.y),
        CGPointMake((CGFloat)w2s2.x, (CGFloat)w2s2.y)
    };
    [outSegments addObject:[NSValue valueWithBytes:&seg objCType:@encode(ESPSkeletonSegment)]];
}

void ESPSkeleton_Add(mach_vm_address_t player_addr, task_t task,
                     mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                     NSMutableArray *outSegments)
{
    if (!player_addr || !task || !camera || !outSegments || w2sW < 10.0f || w2sH < 10.0f) return;

    mach_vm_address_t view = Read<mach_vm_address_t>(player_addr + kViewOffset, task);
    if (!view) return;

    // ВАЖНО: Включаем видимость костей за стеной
    Write<bool>(view + 0x30, true, task);

    mach_vm_address_t bipedmap = Read<mach_vm_address_t>(view + kBipedmapOffset, task);
    if (!bipedmap) return;

    Vector3 head          = get_position(GetBone(bipedmap, Bip_Head, task), task);
    Vector3 neck          = get_position(GetBone(bipedmap, Bip_Neck, task), task);
    Vector3 spine1        = get_position(GetBone(bipedmap, Bip_Spine1, task), task);
    Vector3 spine2        = get_position(GetBone(bipedmap, Bip_Spine2, task), task);
    Vector3 leftUpperarm  = get_position(GetBone(bipedmap, Bip_LeftUpperarm, task), task);
    Vector3 leftForearm   = get_position(GetBone(bipedmap, Bip_LeftForearm, task), task);
    Vector3 leftHand      = get_position(GetBone(bipedmap, Bip_LeftHand, task), task);
    Vector3 leftShoulder  = get_position(GetBone(bipedmap, Bip_LeftShoulder, task), task);
    Vector3 rightShoulder = get_position(GetBone(bipedmap, Bip_RightShoulder, task), task);
    Vector3 rightUpperarm = get_position(GetBone(bipedmap, Bip_RightUpperarm, task), task);
    Vector3 rightForearm  = get_position(GetBone(bipedmap, Bip_RightForearm, task), task);
    Vector3 rightHand     = get_position(GetBone(bipedmap, Bip_RightHand, task), task);
    Vector3 hip           = get_position(GetBone(bipedmap, Bip_Hip, task), task);
    Vector3 leftThigh     = get_position(GetBone(bipedmap, Bip_LeftUpLeg, task), task);
    Vector3 leftCalf      = get_position(GetBone(bipedmap, Bip_LeftLeg, task), task);
    Vector3 leftFoot      = get_position(GetBone(bipedmap, Bip_LeftFoot, task), task);
    Vector3 rightThigh    = get_position(GetBone(bipedmap, Bip_RightUpLeg, task), task);
    Vector3 rightCalf     = get_position(GetBone(bipedmap, Bip_RightLeg, task), task);
    Vector3 rightFoot     = get_position(GetBone(bipedmap, Bip_RightFoot, task), task);

    ConnectBones(head, neck, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(neck, spine2, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(spine2, spine1, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(neck, rightShoulder, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(rightShoulder, rightUpperarm, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(rightUpperarm, rightForearm, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(rightForearm, rightHand, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(neck, leftShoulder, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(leftShoulder, leftUpperarm, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(leftUpperarm, leftForearm, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(leftForearm, leftHand, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(spine1, hip, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(hip, leftThigh, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(leftThigh, leftCalf, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(leftCalf, leftFoot, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(hip, rightThigh, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(rightThigh, rightCalf, camera, w2sW, w2sH, task, outSegments);
    ConnectBones(rightCalf, rightFoot, camera, w2sW, w2sH, task, outSegments);
}
