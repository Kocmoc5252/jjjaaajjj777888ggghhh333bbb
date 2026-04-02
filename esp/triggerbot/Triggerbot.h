//
//  Triggerbot.h
//  Триггербот v2 — стабильный, с гистерезисом
//

#ifndef Triggerbot_h
#define Triggerbot_h

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <mach/mach.h>

struct TriggerbotSettings {
    bool enabled;
    float fov;            // FOV радиус (пикс) - от 1 до 10
    int delayMs;          // задержка между очередями (обратная совместимость)
    bool visibleCheck;    // проверка видимости
    bool drawFov;         // рисовать FOV круг
    bool fovCheck;        // проверять FOV (если false - стреляет всегда)
};

bool Triggerbot_Update(const TriggerbotSettings& settings,
                       mach_vm_address_t localPlayer,
                       mach_vm_address_t playersDictAddr,
                       uint8_t localTeam,
                       task_t task,
                       mach_vm_address_t camera,
                       CGFloat w2sW,
                       CGFloat w2sH);

void Triggerbot_Reset(void);

#endif /* Triggerbot_h */