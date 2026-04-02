# Индикация видимости цели в Aimbot

## Исправления функции IsPlayerVisible

### Структура классов
```
PlayerController + 0xB0 = PlayerOcclusionController
PlayerOcclusionController наследуется от ObjectOccludee

ObjectOccludee:
  0x34 — enum CFDGEAEAAFBHDGH (состояние видимости)
  0x38 — enum CFDGEAEAAFBHDGH (состояние окклюзии)
```

### Правильная реализация

**Triggerbot.mm:**
```objc
static bool IsPlayerVisible(mach_vm_address_t player_addr, task_t task) {
    mach_vm_address_t occlusionController = Read<mach_vm_address_t>(player_addr + 0xB0, task);
    if (!occlusionController) return true;
    
    int visibilityState = Read<int>(occlusionController + 0x34, task);
    int occlusionState  = Read<int>(occlusionController + 0x38, task);
    
    return (visibilityState == 2 && occlusionState != 1);
}
```

**Aimbot.mm:**
```objc
static bool IsVisible(mach_vm_address_t player, task_t task)
{
    mach_vm_address_t occ = Read<mach_vm_address_t>(player + kOcclusionCtrlOffset, task);
    if (!occ) return true;
    
    int vis = Read<int>(occ + kVisibilityState, task);
    int occl = Read<int>(occ + kOcclusionState, task);
    
    return (vis == 2 && occl != 1);
}
```

## Визуальная индикация

### Цвет FOV круга аимбота

- **Зелёный** (RGB: 0.3, 1.0, 0.3) — цель видима, не за стеной
- **Красный** (RGB: 1.0, 0.3, 0.3) — цель за стеной / не видима

### Как это работает

1. `Aimbot_Update` теперь принимает дополнительный параметр `bool *outTargetVisible`
2. При поиске цели сохраняется её состояние видимости через `IsVisible()`
3. Информация передаётся обратно в `esp.mm` через параметр
4. В `updateBoxes` цвет FOV круга меняется в зависимости от `_aimbotTargetVisible`

### Изменения в коде

**Aimbot.h:**
```objc
bool Aimbot_Update(const AimbotSettings& settings,
                   mach_vm_address_t localPlayer,
                   mach_vm_address_t playersDictAddr,
                   uint8_t localTeam,
                   task_t task,
                   mach_vm_address_t camera,
                   CGFloat w2sW,
                   CGFloat w2sH,
                   bool *outTargetVisible);  // Новый параметр
```

**Aimbot.mm:**
```objc
bool targetVisible = false;

for (int i = 0; i < count; i++) {
    // ...
    bool isVisible = IsVisible(p, task);
    
    if (settings.visibleCheck && !isVisible) continue;
    
    // ...
    if (dist < bestDist) {
        bestDist = dist;
        bestPos  = headPos;
        found    = true;
        targetVisible = isVisible;  // Сохраняем состояние
    }
}

// В конце функции
if (outTargetVisible) *outTargetVisible = targetVisible;
```

**esp.mm:**
```objc
// В update_data
BOOL aimbotTargetVisible = NO;
bool targetVisible = false;
Aimbot_Update(aimSettings, localPlayer, playersDictAddr, localTeam,
             task, camera, w2sW, w2sH, &targetVisible);
aimbotTargetVisible = targetVisible;

// В dispatch_async
[wself setAimbotTargetVisible:aimbotTargetVisible];

// В updateBoxes
if (_aimbotTargetVisible) {
    _aimbotFovLayer.strokeColor = [UIColor colorWithRed:0.3 green:1.0 blue:0.3 alpha:0.8].CGColor;  // Зелёный
} else {
    _aimbotFovLayer.strokeColor = [UIColor colorWithRed:1.0 green:0.3 blue:0.3 alpha:0.8].CGColor;  // Красный
}
```

## Логика проверки

### visibilityState
- `2` = видим (Visible)
- Другие значения = не видим

### occlusionState  
- `1` = заокклюжен (за стеной)
- Другие значения = не заокклюжен

### Итоговое условие
```objc
return (visibilityState == 2 && occlusionState != 1);
```

Цель считается видимой только если:
- Состояние видимости = 2 (Visible)
- И НЕ заокклюжена (occlusionState != 1)

## Примечания

- Если `PlayerOcclusionController` не найден — считаем цель видимой (return true)
- Цвет FOV меняется в реальном времени в зависимости от видимости ближайшей цели
- Работает только когда аимбот включен и FOV отображается
