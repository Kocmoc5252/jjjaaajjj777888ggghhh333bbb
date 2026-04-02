# Aimbot Integration

Автоматическое наведение на ближайшего врага с поддержкой отладочных логов.

## Файлы

- `Aimbot.h` - заголовочный файл с объявлениями
- `Aimbot.mm` - реализация аимбота с логированием

## Интеграция

Аимбот полностью интегрирован в ESP_View:

### Свойства в esp.h

```objc
@property (nonatomic, assign) BOOL aimbotEnabled;
@property (nonatomic, assign) CGFloat aimbotFov;           // радиус FOV в пикселях
@property (nonatomic, assign) BOOL aimbotFovCheck;         // использовать FOV-фильтр
@property (nonatomic, assign) BOOL aimbotDrawFov;          // рисовать круг FOV
@property (nonatomic, assign) CGFloat aimbotSmooth;        // 0 = мгновенно, 1-20 = плавно
@property (nonatomic, assign) NSInteger aimbotHitboxType;  // 0=head, 1=neck, 2=chest, 3=body
@property (nonatomic, assign) BOOL aimbotVisibleCheck;     // проверка видимости
@property (nonatomic, assign) BOOL aimbotDebugLog;         // включить отладочные логи
```

### Настройки по умолчанию

```objc
_aimbotEnabled = NO;
_aimbotFov = 100.0;
_aimbotFovCheck = YES;
_aimbotDrawFov = NO;
_aimbotSmooth = 3.0;       // умеренный smooth
_aimbotHitboxType = 0;     // голова
_aimbotVisibleCheck = NO;
_aimbotDebugLog = NO;
```

## Использование

### Включение через NSNotification

```objc
NSDictionary *settings = @{
    @"aimbotEnabled": @YES,
    @"aimbotFov": @150.0,
    @"aimbotFovCheck": @YES,
    @"aimbotDrawFov": @YES,
    @"aimbotSmooth": @5.0,
    @"aimbotHitboxType": @0,  // 0=head, 1=neck, 2=chest, 3=body
    @"aimbotVisibleCheck": @NO,
    @"aimbotDebugLog": @YES   // включить логи для отладки
};

[[NSNotificationCenter defaultCenter] postNotificationName:@"ESPSettingsChanged"
                                                    object:nil
                                                  userInfo:settings];
```

## Отладка

### Включение логов

Установите `aimbotDebugLog = YES` для включения детальных логов:

```objc
@{@"aimbotDebugLog": @YES}
```

### Логи выводятся в:

1. **NSLog** - стандартный вывод в консоль
2. **NSNotification "ESP_DebugInfo"** - для отображения в UI

### Пример подписки на логи:

```objc
[[NSNotificationCenter defaultCenter] addObserver:self
                                         selector:@selector(handleAimbotLog:)
                                             name:@"ESP_DebugInfo"
                                           object:nil];

- (void)handleAimbotLog:(NSNotification *)notification {
    NSDictionary *info = notification.userInfo;
    NSString *source = info[@"source"];      // "Aimbot"
    NSString *message = info[@"message"];    // текст лога
    NSNumber *timestamp = info[@"timestamp"];
    
    if ([source isEqualToString:@"Aimbot"]) {
        NSLog(@"[AIMBOT DEBUG] %@", message);
    }
}
```

### Типы логов

- **Инициализация**: "Aimbot state reset"
- **Ошибки**: "Failed to read AimController", "Failed to get camera position"
- **Смена оружия**: "Weapon changed: X -> Y"
- **Прыжки углов**: "Angle jump detected: pitch=X, yaw=Y"
- **Поиск целей**: "No target found (checked: X, filtered: Y)"
- **Захват цели**: "Target acquired at distance: X pixels"
- **Наведение**: "Aiming: pitch X->Y, yaw A->B (smooth: Z)"

## Параметры

### aimbotFov
Радиус FOV в пикселях. Цели за пределами этого радиуса игнорируются.
- Рекомендуемые значения: 50-200

### aimbotSmooth
Плавность наведения:
- `0.0` - мгновенное наведение (может выглядеть подозрительно)
- `1.0-5.0` - быстрое плавное наведение
- `5.0-10.0` - умеренное наведение
- `10.0-20.0` - медленное плавное наведение

### aimbotHitboxType
Точка наведения:
- `0` - голова (0x20)
- `1` - шея (0x28)
- `2` - грудь (0x30)
- `3` - тело/бедра (0x88)

### aimbotVisibleCheck
Проверка видимости через OcclusionController:
- `YES` - наводиться только на видимых врагов
- `NO` - наводиться на всех врагов в FOV

## Визуализация

Зелёный круг FOV отображается когда:
- `aimbotEnabled = YES`
- `aimbotDrawFov = YES`

Цвет: зелёный (RGB: 0.3, 1.0, 0.3, alpha: 0.8)

## Anti-Jitter

Аимбот автоматически пропускает кадры при:
- Смене оружия
- Резких прыжках углов (>45° pitch/yaw)

Это предотвращает дёрганье прицела при переключении оружия или быстрых поворотах.

## Адаптивный Smooth

Smooth автоматически адаптируется к расстоянию до цели:
- Большие дельты углов (>10°) → медленнее (×0.7)
- Маленькие дельты (<2°) → быстрее (×0.9)

Это делает наведение более естественным.
