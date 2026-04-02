//
//  ESPSmartTarget.h
//  Smart Targeting System
//
//  Фичи:
//  1. Подсветка ближайшей кости к прицелу (highlight на скелетоне)
//  2. Кружок-прицел на кости куда попадёт пуля
//  3. Nearest Bone Aimbot — наводит на ближайшую кость к прицелу
//  4. Линия от прицела до целевой кости
//

#ifndef ESPSmartTarget_h
#define ESPSmartTarget_h

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <mach/mach.h>

// Зона тела для UI
typedef NS_ENUM(int, BodyZone) {
    BodyZone_None     = -1,
    BodyZone_Head     = 0,
    BodyZone_Neck     = 1,
    BodyZone_Chest    = 2,
    BodyZone_Stomach  = 3,
    BodyZone_LeftArm  = 4,
    BodyZone_RightArm = 5,
    BodyZone_LeftLeg  = 6,
    BodyZone_RightLeg = 7,
};

// Результат таргетинга
struct SmartTargetResult {
    bool hasTarget;              // есть ли враг в FOV
    int  targetBoneZone;         // BodyZone куда попадёт
    float distToCenter;          // расстояние до центра экрана (px)
    CGPoint boneScreenPos;       // экранная позиция целевой кости
    uint32_t boneOffset;         // оффсет кости в BipedMap (для аимбота)
    mach_vm_address_t playerAddr; // адрес врага
};

// Полный анализ: ищет ближайшего врага, определяет кость, генерирует визуал.
// Вызывать 1 раз за кадр из update_data.
//
// outHighlight — сегменты подсвеченных костей (отдельный цветной слой)
// outTargetCircle — кружок на целевой кости
// outTargetLine — линия от прицела до кости (snap line)
SmartTargetResult ESPSmartTarget_Update(mach_vm_address_t playersDictAddr,
                                        uint8_t localTeam,
                                        task_t task,
                                        mach_vm_address_t camera,
                                        CGFloat w2sW, CGFloat w2sH,
                                        float fovRadius,                    // FOV радиус (px)
                                        bool visibleCheck,                  // проверять видимость
                                        int preferredTargetType,            // 0=Head, 1=Neck, 2=Chest, 3=Body
                                        NSMutableArray *outHighlight,       // подсветка костей зоны
                                        NSMutableArray *outTargetCircle,    // кружок на кости
                                        NSMutableArray *outTargetLine       // линия прицел→кость
                                        );

// Получить название зоны (для UI)
NSString* ESPSmartTarget_ZoneName(int zone);

// Множитель урона для зоны (для UI отображения)
float ESPSmartTarget_DamageMultiplier(int zone);

#endif /* ESPSmartTarget_h */