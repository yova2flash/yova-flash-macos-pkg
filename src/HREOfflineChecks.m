#import "HREOfflineChecks.h"
#import <dlfcn.h>
#import <objc/runtime.h>
#include <stdio.h>

static NSString * const kSetupKitPath = @"/System/Library/PrivateFrameworks/SetupKit.framework/SetupKit";

NSDictionary<NSString *, id> *HRERecoveryFields(NSData *data) {
    if (data.length < 2) return nil;
    const uint8_t *b = data.bytes;
    // Apple company identifier, little endian 0x004c.
    if (b[0] != 0x4c || b[1] != 0x00) return nil;
    NSDictionary *match = nil;
    NSUInteger pos = 2;
    while (pos < data.length) {
        if (data.length - pos < 2) return nil;
        uint8_t type = b[pos++];
        uint8_t length = b[pos++];
        if ((NSUInteger)length > data.length - pos) return nil;
        if (type == 0x0f && length >= 3 && b[pos + 1] == 0x25) {
            if ((b[pos] & 0x80) && length < 5) return nil;
            match = @{@"nearbyActionType": @37,
                      @"nearbyActionFlags": @(b[pos]),
                      @"nearbyActionLength": @(length)};
        }
        pos += length;
    }
    return match;
}

BOOL HREReviewedConfig(id config) {
    if (![config isKindOfClass:[NSDictionary class]]) return NO;
    NSDictionary *c = config;
    return [c[@"NeRDIntent"] isEqual:@"NeRDIntentRecoveryMenu"] &&
           [c[@"NeRDSupportsMessaging"] isEqual:@YES] &&
           [c[@"NeRDSupportsOOBMessaging"] isEqual:@YES] &&
           [c[@"NeRDVersionKey"] isEqual:@2] &&
           [c[@"NeRDSupportsEACS"] isEqual:@NO];
}

BOOL HREAllowedBusinessMessage(id eventID, id message) {
    if (![eventID isEqual:@"osrEventID"]) return NO;
    if (![message isKindOfClass:[NSDictionary class]]) return NO;
    NSDictionary *m = message;
    if (m.count != 1) return NO;
    return [m[@"NeRDCommand"] isEqual:@"NeRDCommandEACS"];
}

NSArray<NSString *> *HREMissingSetupKitSelectors(void) {
    static BOOL loaded = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        loaded = (dlopen(kSetupKitPath.UTF8String, RTLD_LAZY | RTLD_LOCAL) != NULL);
    });
    if (!loaded) return @[@"SetupKit.framework (dlopen failed)"];

    NSDictionary<NSString *, NSArray<NSString *> *> *required = @{
        @"SKDevice": @[@"setIdentifier:"],
        @"SKEventBasicConfigUpdated": @[@"basicConfig"],
        @"SKSetupClient": @[
            @"setPeerDevice:", @"setSetupType:", @"setPasswordType:",
            @"setSkipWifi:", @"skipWifi", @"setClientConfig:",
            @"setDispatchQueue:", @"setControlFlags:", @"setConditionalPersistent:",
            @"setPersistentPairing:", @"setReversePairing:", @"setEventHandler:",
            @"setAuthPromptHandler:", @"setAuthCompletionHandler:",
            @"setOverallCompletionHandler:",
            @"registerEventID:options:eventHandler:completionHandler:",
            @"sendEventID:eventMessage:options:completionHandler:",
            @"activateWithCompletion:", @"_activateBLEWithCompletion:",
            @"_prepareSteps", @"_addStep:", @"_runSteps", @"tryPassword:", @"invalidate"
        ]
    };

    NSMutableArray *missing = [NSMutableArray array];
    for (NSString *className in required) {
        Class cls = NSClassFromString(className);
        for (NSString *selectorName in required[className]) {
            Method method = cls ? class_getInstanceMethod(cls, NSSelectorFromString(selectorName)) : NULL;
            if (!method) [missing addObject:[NSString stringWithFormat:@"%@ %@", className, selectorName]];
        }
    }
    return missing.copy;
}

int HRERunOfflineSelfTests(void) {
    const uint8_t cases[][10] = {
        {0x4c,0,0x0f,3,0x40,0x25,0},
        {0x4c,0,0x0f,5,0x80,0x25,1,2,3},
        {0x4c,0,0x0f,5,0x40,0x25,0},
        {0x4c,0,0x0f,2,0x40,0x25},
        {0x4c,0,0x0f,3,0x40,0x27,0},
        {0x4c,0,0x0f,3,0x40,0x25,0,1},
        {0x4c,0,0x0f,3,0x80,0x25,0},
        {0x4d,0,0x0f,3,0x40,0x25,0}
    };
    const NSUInteger lengths[] = {7,9,7,6,7,8,7,7};
    for (NSUInteger i = 0; i < 8; i++) {
        NSData *d = [NSData dataWithBytes:cases[i] length:lengths[i]];
        BOOL matched = HRERecoveryFields(d) != nil;
        if (matched != (i < 2)) { fprintf(stderr, "Parser case %lu failed\n", (unsigned long)i); return 1; }
    }

    NSDictionary *good = @{@"NeRDIntent":@"NeRDIntentRecoveryMenu",
                           @"NeRDSupportsMessaging":@YES,
                           @"NeRDSupportsOOBMessaging":@YES,
                           @"NeRDVersionKey":@2,
                           @"NeRDSupportsEACS":@NO};
    if (!HREReviewedConfig(good) || HREReviewedConfig(nil) || HREReviewedConfig(@"invalid")) return 1;
    for (NSString *key in good.allKeys) {
        NSMutableDictionary *m = good.mutableCopy;
        [m removeObjectForKey:key];
        if (HREReviewedConfig(m)) return 1;
    }
    NSMutableDictionary *wrongIntent = good.mutableCopy;
    wrongIntent[@"NeRDIntent"] = @"NeRDIntentRecovery";
    if (HREReviewedConfig(wrongIntent)) return 1;

    if (!HREAllowedBusinessMessage(@"osrEventID", @{@"NeRDCommand":@"NeRDCommandEACS"})) return 1;
    for (NSString *command in @[@"NeRDCommandRecover", @"NeRDCommandReboot", @"NeRDOOBCommandSelectSU"]) {
        if (HREAllowedBusinessMessage(@"osrEventID", @{@"NeRDCommand":command})) return 1;
    }
    if (HREAllowedBusinessMessage(@"other", @{@"NeRDCommand":@"NeRDCommandEACS"})) return 1;
    if (HREAllowedBusinessMessage(@"osrEventID", @{@"NeRDCommand":@"NeRDCommandEACS", @"extra":@YES})) return 1;

    puts("Offline parser, config guard, and command guard checks passed. No SetupKit load or device access.");
    return 0;
}

int HRECheckSetupKitMetadata(void) {
    NSArray *missing = HREMissingSetupKitSelectors();
    if (missing.count) {
        fprintf(stderr, "SetupKit metadata check FAILED (%lu missing):\n", (unsigned long)missing.count);
        for (NSString *item in missing) fprintf(stderr, "  MISSING %s\n", item.UTF8String);
        return 1;
    }
    puts("SetupKit metadata check passed. No client instantiated, no scan, no connection.");
    return 0;
}
