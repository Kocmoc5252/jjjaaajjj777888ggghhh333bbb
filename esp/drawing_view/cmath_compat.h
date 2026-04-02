#ifndef CMATH_COMPAT_H
#define CMATH_COMPAT_H

// Suppress C++ standard library compatibility warnings when mixing SDK versions
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wbuiltin-requires-header"
#pragma clang diagnostic ignored "-Wundeclared-selector"

#include <math.h>

// Define missing symbols that may not exist in older iOS SDKs
#if !__has_builtin(__builtin_signbit)
  // signbit is available in iOS 13.7+ math.h
#endif

#pragma clang diagnostic pop

#endif // CMATH_COMPAT_H
