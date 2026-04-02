//
//  ESPPlayerPosition.h
//  Позиция игрока из transform.
//

#import "../helpers/Vector3.h"
#import <mach/mach.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Возвращает 1 если позиция получена, 0 если нет. outRoot — позиция ног (мир).
int ESPPlayerPosition_Get(mach_vm_address_t player_addr, task_t task, Vector3 *outRoot);

#ifdef __cplusplus
}
#endif
