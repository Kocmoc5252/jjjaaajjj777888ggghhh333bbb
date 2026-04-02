//
//  KillSound.h
//  Kill Sound - воспроизводит звук при убийстве игрока
//

#ifndef KillSound_h
#define KillSound_h

#import <Foundation/Foundation.h>
#import <mach/mach.h>

// Инициализация системы killsound
void KillSound_Init(void);

// Регистрация попадания в игрока (вызывается из HitSound)
void KillSound_RegisterHit(mach_vm_address_t playerAddr);

// Обновление - проверяет убийства и воспроизводит звук
void KillSound_Update(mach_vm_address_t localPlayer, task_t task);

// Включить/выключить killsound
void KillSound_SetEnabled(BOOL enabled);
BOOL KillSound_IsEnabled(void);

// Установить/получить тип звука killsound
void KillSound_SetType(NSInteger type);
NSInteger KillSound_GetType(void);

// Очистка
void KillSound_Cleanup(void);

#endif /* KillSound_h */
