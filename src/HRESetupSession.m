#import "HRESetupSession.h"
#import "HREOfflineChecks.h"
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

@interface HRESetupSession ()
@property (nonatomic, strong) id client;
@property (nonatomic, strong) NSTimer *deadline;
@property (nonatomic, assign) BOOL done;
@property (nonatomic, assign) BOOL prompted;
@property (nonatomic, assign) BOOL pairingConfirmed;
@property (nonatomic, assign) BOOL eacsSent;
@property (nonatomic, assign) BOOL configValidated;
@property (nonatomic, assign) BOOL eventRegistered;
@property (nonatomic, assign) NSUInteger stepCount;
@property (nonatomic, copy, readwrite) NSString *targetUUID;
- (void)notifyStatus:(NSString *)status;
- (void)abortWithMessage:(NSString *)message;
- (void)armDeadline;
- (void)finish:(HRESessionStatus)status message:(NSString *)message;
- (void)sendEACSIfReady;
@end

static __weak HRESetupSession *gActiveSession = nil;
static Class gBaseClass = Nil;
static Class gGuardedClass = Nil;
static char kHREClientSessionKey;

static HRESetupSession *HREGuardedSession(id client) {
    HRESetupSession *session = objc_getAssociatedObject(client, &kHREClientSessionKey);
    return (session && session == gActiveSession) ? session : nil;
}

static void HREObj(id o, NSString *selectorName, id value) {
    ((void (*)(id, SEL, id))objc_msgSend)(o, NSSelectorFromString(selectorName), value);
}
static void HREInt(id o, NSString *selectorName, int value) {
    ((void (*)(id, SEL, int))objc_msgSend)(o, NSSelectorFromString(selectorName), value);
}
static void HREBool(id o, NSString *selectorName, BOOL value) {
    ((void (*)(id, SEL, BOOL))objc_msgSend)(o, NSSelectorFromString(selectorName), value);
}
static id HREGet(id o, NSString *selectorName) {
    return ((id (*)(id, SEL))objc_msgSend)(o, NSSelectorFromString(selectorName));
}

// Only the reviewed BasicConfig step is allowed, and only once.
static void HREOnlyBasicStep(id self, SEL sel, id step) {
    HRESetupSession *session = HREGuardedSession(self);
    if (!session || session.done ||
        ![NSStringFromClass([step class]) isEqualToString:@"SKStepBasicConfigClient"] ||
        ++session.stepCount != 1) {
        [session abortWithMessage:@"Blocked unexpected or additional SetupKit step; no connection was activated."];
        return;
    }
    struct objc_super info = { self, gBaseClass };
    ((void (*)(struct objc_super *, SEL, id))objc_msgSendSuper)(&info, sel, step);
}

// The only application message this app can ever submit.
static void HREGuardedBusinessEvent(id self, SEL sel, id eventID, id message, id options, id completion) {
    HRESetupSession *session = HREGuardedSession(self);
    if (!session || session.done || !session.pairingConfirmed || !session.configValidated ||
        !session.eventRegistered || session.eacsSent || !HREAllowedBusinessMessage(eventID, message)) {
        [session abortWithMessage:@"Blocked unexpected, premature, or repeated application command."];
        return;
    }
    session.eacsSent = YES;
    [session notifyStatus:@"Sending ONE NeRDCommandEACS command..."];
    struct objc_super info = { self, gBaseClass };
    ((void (*)(struct objc_super *, SEL, id, id, id, id))objc_msgSendSuper)(&info, sel, eventID, message, options, completion);
}

static BOOL HREGuardedRunSteps(id self, SEL sel) {
    HRESetupSession *session = HREGuardedSession(self);
    if (!session || session.done) {
        [session abortWithMessage:@"Setup steps were requested after the session ended."];
        return NO;
    }
    if (session.stepCount != 1) {
        [session abortWithMessage:@"Setup steps were requested before the single reviewed step was prepared."];
        return NO;
    }
    struct objc_super info = { self, gBaseClass };
    return ((BOOL (*)(struct objc_super *, SEL))objc_msgSendSuper)(&info, sel);
}

@implementation HRESetupSession

- (instancetype)initWithUUID:(NSString *)uuid delegate:(id<HRESetupSessionDelegate>)delegate {
    self = [super init];
    if (self) {
        _targetUUID = uuid.copy;
        _delegate = delegate;
    }
    return self;
}

- (void)dealloc {
    [_deadline invalidate];
}

- (void)notifyStatus:(NSString *)status {
    if (!status) return;
    if ([NSThread isMainThread]) {
        [self.delegate setupSession:self didChangeStatus:status];
    } else {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf.delegate setupSession:weakSelf didChangeStatus:status];
        });
    }
}

- (void)abortWithMessage:(NSString *)message {
    [self notifyStatus:message];
    [self finish:HRESessionStatusFailed message:message];
}

- (void)armDeadline {
    [self.deadline invalidate];
    __weak typeof(self) weakSelf = self;
    self.deadline = [NSTimer scheduledTimerWithTimeInterval:120
                                                    repeats:NO
                                                      block:^(NSTimer *timer) {
        (void)timer;
        [weakSelf finish:HRESessionStatusFailed
                 message:@"120s deadline reached; erase outcome uncertain. Do NOT retry immediately."];
    }];
}

- (void)finish:(HRESessionStatus)status message:(NSString *)message {
    if (self.done) return;
    self.done = YES;
    [self.deadline invalidate];
    self.deadline = nil;
    if (self.client) {
        objc_setAssociatedObject(self.client, &kHREClientSessionKey, nil, OBJC_ASSOCIATION_ASSIGN);
        ((void (*)(id, SEL))objc_msgSend)(self.client, NSSelectorFromString(@"invalidate"));
    }
    gActiveSession = nil;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf.delegate setupSession:weakSelf didFinish:status message:message ?: @"Session ended."];
    });
}

- (void)cancel {
    if (self.done) return;
    [self finish:HRESessionStatusCancelled message:@"Operation cancelled by user."];
}

- (void)submitPairingCode:(NSString *)code {
    if (self.done || !self.client || self.pairingConfirmed) return;
    NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    BOOL valid = code.length == 6 && [code rangeOfCharacterFromSet:nonDigits].location == NSNotFound;
    if (!valid) {
        [self finish:HRESessionStatusFailed message:@"Invalid pairing code (must be 6 digits). No command sent."];
        return;
    }
    [self notifyStatus:@"Submitting pairing code..."];
    HREObj(self.client, @"tryPassword:", code);
}

- (void)sendEACSIfReady {
    if (self.done || !self.pairingConfirmed || !self.configValidated ||
        !self.eventRegistered || self.eacsSent || !self.client) return;
    __weak typeof(self) weakSelf = self;
    void (^completion)(NSError *) = ^(NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.done) return;
        if (error) {
            [self finish:HRESessionStatusFailed
                 message:@"EACS transport error: outcome uncertain; do NOT retry automatically."];
        } else {
            [self notifyStatus:@"Erase command accepted; waiting for device state..."];
        }
    };
    ((void (*)(id, SEL, id, id, id, id))objc_msgSend)(
        self.client,
        NSSelectorFromString(@"sendEventID:eventMessage:options:completionHandler:"),
        @"osrEventID",
        @{@"NeRDCommand": @"NeRDCommandEACS"},
        nil,
        completion);
}

- (void)start {
    NSArray *missing = HREMissingSetupKitSelectors();
    if (missing.count) {
        [self finish:HRESessionStatusFailed
             message:[NSString stringWithFormat:@"Required SetupKit selectors are missing (%lu). No connection attempted.",
                      (unsigned long)missing.count]];
        return;
    }

    gBaseClass = NSClassFromString(@"SKSetupClient");
    if (!gBaseClass) {
        [self finish:HRESessionStatusFailed message:@"SKSetupClient is unavailable; no connection attempted."];
        return;
    }

    if (![[NSUUID alloc] initWithUUIDString:self.targetUUID]) {
        [self finish:HRESessionStatusFailed message:@"Invalid target UUID; no connection attempted."];
        return;
    }

    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class guarded = objc_allocateClassPair(gBaseClass, "HREGuardedSetupClient", 0);
        if (!guarded) return;
        Method add = class_getInstanceMethod(gBaseClass, NSSelectorFromString(@"_addStep:"));
        Method business = class_getInstanceMethod(gBaseClass, NSSelectorFromString(@"sendEventID:eventMessage:options:completionHandler:"));
        Method run = class_getInstanceMethod(gBaseClass, NSSelectorFromString(@"_runSteps"));
        BOOL ok = add && business && run &&
                  class_addMethod(guarded, NSSelectorFromString(@"_addStep:"),
                                  (IMP)HREOnlyBasicStep, method_getTypeEncoding(add)) &&
                  class_addMethod(guarded, NSSelectorFromString(@"sendEventID:eventMessage:options:completionHandler:"),
                                  (IMP)HREGuardedBusinessEvent, method_getTypeEncoding(business)) &&
                  class_addMethod(guarded, NSSelectorFromString(@"_runSteps"),
                                  (IMP)HREGuardedRunSteps, method_getTypeEncoding(run));
        if (!ok) {
            objc_disposeClassPair(guarded);
            return;
        }
        objc_registerClassPair(guarded);
        gGuardedClass = guarded;
    });
    if (!gGuardedClass) {
        [self finish:HRESessionStatusFailed message:@"Could not install all SetupKit guards; no connection attempted."];
        return;
    }

    gActiveSession = self;
    self.done = NO;
    self.prompted = NO;
    self.pairingConfirmed = NO;
    self.eacsSent = NO;
    self.configValidated = NO;
    self.eventRegistered = NO;
    self.stepCount = 0;

    id client = [[gGuardedClass alloc] init];
    self.client = client;
    objc_setAssociatedObject(client, &kHREClientSessionKey, self, OBJC_ASSOCIATION_ASSIGN);
    id device = [[NSClassFromString(@"SKDevice") alloc] init];
    HREObj(device, @"setIdentifier:", self.targetUUID);
    HREObj(client, @"setPeerDevice:", device);
    HREObj(client, @"setDispatchQueue:", dispatch_get_main_queue());
    HREInt(client, @"setSetupType:", 1);
    HREInt(client, @"setPasswordType:", 2);
    HREInt(client, @"setControlFlags:", 0); // BLE path in the audited flow.
    HREBool(client, @"setSkipWifi:", YES);
    HREBool(client, @"setPersistentPairing:", NO);
    HREBool(client, @"setConditionalPersistent:", NO);
    HREBool(client, @"setReversePairing:", NO);
    BOOL skipWifi = ((BOOL (*)(id, SEL))objc_msgSend)(client, NSSelectorFromString(@"skipWifi"));
    if (!skipWifi) {
        [self abortWithMessage:@"Failed to verify skipWifi=YES; no connection attempted."];
        return;
    }
    HREObj(client, @"setClientConfig:", @{@"NeRDVersionKey":@2,
                                          @"NeRDSupportsMessaging":@YES,
                                          @"NeRDSupportsOOBMessaging":@YES});

    __weak typeof(self) weakSelf = self;
    HREObj(client, @"setEventHandler:", ^(id event) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.done) return;
        if (![event isKindOfClass:NSClassFromString(@"SKEventBasicConfigUpdated")]) {
            [self notifyStatus:[NSString stringWithFormat:@"Setup event class: %@", NSStringFromClass([event class])]];
            return;
        }
        id config = HREGet(event, @"basicConfig");
        if (!HREReviewedConfig(config)) {
            [self abortWithMessage:@"Device config differs from reviewed conditions; no erase sent."];
            return;
        }
        self.configValidated = YES;
        [self notifyStatus:@"Config verified (RecoveryMenu v2)."];
        [self sendEACSIfReady];
    });

    HREObj(client, @"setAuthPromptHandler:", ^(int passwordType, unsigned flags, int throttle) {
        __strong typeof(weakSelf) self = weakSelf;
        (void)flags;
        if (!self || self.done) return;
        if (self.prompted || throttle > 0 || throttle < -1 || passwordType != 2) {
            [self abortWithMessage:@"Unexpected or throttled authentication prompt; stopping."];
            return;
        }
        self.prompted = YES;
        [self notifyStatus:@"Pairing... waiting for the 6-digit code on the selected device."];
        [self.delegate setupSessionNeedsPairingCode:self];
    });

    HREObj(client, @"setAuthCompletionHandler:", ^(NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.done) return;
        if (error) {
            [self finish:HRESessionStatusFailed
                 message:[NSString stringWithFormat:@"Pairing failed (%@ %ld); no retry.", error.domain, (long)error.code]];
        } else {
            self.pairingConfirmed = YES;
            [self notifyStatus:@"Pairing succeeded; checking device config..."];
            [self sendEACSIfReady];
        }
    });

    HREObj(client, @"setOverallCompletionHandler:", ^(NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.done) return;
        if (error) {
            [self finish:HRESessionStatusFailed
                 message:[NSString stringWithFormat:@"Setup ended (%@ %ld); erase outcome uncertain. Do NOT retry automatically.",
                          error.domain, (long)error.code]];
        } else if (!self.configValidated) {
            [self finish:HRESessionStatusFailed message:@"Setup ended without validated config; no command sent."];
        } else {
            [self notifyStatus:@"Local setup steps completed; waiting for device state."];
        }
    });

    void (^messageHandler)(id, id, id) = ^(id eventID, id message, id options) {
        __strong typeof(weakSelf) self = weakSelf;
        (void)options;
        if (!self || self.done || ![eventID isEqual:@"osrEventID"]) return;
        if (![message isKindOfClass:[NSDictionary class]]) return;
        id state = message[@"NeRDState"];
        if (![state isKindOfClass:[NSString class]]) return;
        [self notifyStatus:[NSString stringWithFormat:@"Device state: %@", state]];
        if ([state isEqual:@"NeRDStateEACSSuccess"]) {
            if (!self.eacsSent) {
                [self finish:HRESessionStatusFailed message:@"Unexpected status before our command; stopping."];
                return;
            }
            [self finish:HRESessionStatusSuccess
                 message:@"Device reports EACS marking success. Verify erase and OS version after reboot."];
        } else if ([state isEqual:@"NeRDStateEACSFailed"]) {
            [self finish:HRESessionStatusFailed message:@"Device reported NeRDStateEACSFailed. No fallback command sent."];
        } else {
            [self finish:HRESessionStatusFailed message:@"Unexpected device state; stopping without further commands."];
        }
    };

    void (^registered)(NSError *) = ^(NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.done) return;
        if (error) {
            [self finish:HRESessionStatusFailed message:@"Could not register local status receiver; no command sent."];
            return;
        }
        self.eventRegistered = YES;
        [self sendEACSIfReady];
    };

    ((void (*)(id, SEL, id, id, id, id))objc_msgSend)(
        client,
        NSSelectorFromString(@"registerEventID:options:eventHandler:completionHandler:"),
        @"osrEventID", nil, messageHandler, registered);

    [self armDeadline];
    [self notifyStatus:[NSString stringWithFormat:@"Connecting only to explicitly selected UUID %@...", self.targetUUID]];

    if (![client respondsToSelector:NSSelectorFromString(@"_prepareSteps")]) {
        [self abortWithMessage:@"This macOS SetupKit does not expose _prepareSteps; stopping."];
        return;
    }
    ((void (*)(id, SEL))objc_msgSend)(client, NSSelectorFromString(@"_prepareSteps"));
    if (self.done) return;
    if (self.stepCount != 1) {
        [self abortWithMessage:@"Expected exactly one BasicConfig step; aborting."];
        return;
    }
    if (![client respondsToSelector:NSSelectorFromString(@"_activateBLEWithCompletion:")]) {
        [self abortWithMessage:@"This macOS SetupKit does not expose _activateBLEWithCompletion:; stopping."];
        return;
    }
    HREObj(client, @"_activateBLEWithCompletion:", ^(NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.done) return;
        if (error) {
            [self finish:HRESessionStatusFailed
                 message:[NSString stringWithFormat:@"BLE activation failed (%@ %ld).", error.domain, (long)error.code]];
        }
    });
}

@end
