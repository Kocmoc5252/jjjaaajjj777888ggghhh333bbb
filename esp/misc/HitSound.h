//
//  HitSound.h
//  Hit Sound - воспроизводит звук при попадании в игрока
//

#ifndef HitSound_h
#define HitSound_h

#import <Foundation/Foundation.h>
#import <mach/mach.h>

// Инициализация системы hitsound
void HitSound_Init(void);

// Обновление - проверяет новые попадания и воспроизводит звук
void HitSound_Update(mach_vm_address_t localPlayer, task_t task);

// Включить/выключить hitsound
void HitSound_SetEnabled(BOOL enabled);
BOOL HitSound_IsEnabled(void);

// Установить/получить тип звука hitsound
void HitSound_SetType(NSInteger type);
NSInteger HitSound_GetType(void);

// Очистка
void HitSound_Cleanup(void);

#endif /* HitSound_h */
