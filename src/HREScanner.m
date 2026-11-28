#import "HREScanner.h"
#import "HREOfflineChecks.h"

@interface HREScanner ()
@property (nonatomic, strong) CBCentralManager *central;
@property (nonatomic, strong) NSMutableSet<NSString *> *seen;
@property (nonatomic, strong) NSTimer *deadline;
@property (nonatomic, assign, readwrite) BOOL scanning;
@end

@implementation HREScanner

- (instancetype)init {
    self = [super init];
    if (self) _seen = [NSMutableSet set];
    return self;
}

- (void)startScanForSeconds:(NSTimeInterval)seconds {
    if (self.scanning) return;
    self.seen = [NSMutableSet set];
    [self.delegate scannerDidUpdateStatus:@"Starting Bluetooth..."];
    self.central = [[CBCentralManager alloc] initWithDelegate:self
                                                       queue:dispatch_get_main_queue()
                                                     options:@{CBCentralManagerOptionShowPowerAlertKey:@NO}];
    self.scanning = YES;
    [self.delegate scannerDidUpdateStatus:[NSString stringWithFormat:@"Scanning for Nearby Recovery devices (%.0fs)...", seconds]];
    __weak typeof(self) weakSelf = self;
    self.deadline = [NSTimer scheduledTimerWithTimeInterval:seconds
                                                    repeats:NO
                                                      block:^(NSTimer *timer) {
        (void)timer;
        [weakSelf stopScan];
    }];
}

- (void)stopScan {
    if (self.deadline) { [self.deadline invalidate]; self.deadline = nil; }
    if (self.central.state == CBManagerStatePoweredOn) [self.central stopScan];
    self.central.delegate = nil;
    self.central = nil;
    if (self.scanning) {
        self.scanning = NO;
        [self.delegate scannerDidStopWithFoundCount:self.seen.count];
    } else {
        [self.delegate scannerDidUpdateStatus:@"Scan stopped."];
    }
}

- (void)centralManagerDidUpdateState:(CBCentralManager *)central {
    switch (central.state) {
        case CBManagerStatePoweredOn:
            [central scanForPeripheralsWithServices:nil
                                            options:@{CBCentralManagerScanOptionAllowDuplicatesKey:@NO}];
            break;
        case CBManagerStateUnauthorized:
        case CBManagerStateUnsupported:
            [self.delegate scannerDidUpdateStatus:[NSString stringWithFormat:@"Bluetooth unavailable (state=%ld).", (long)central.state]];
            [self stopScan];
            break;
        default:
            [self.delegate scannerDidUpdateStatus:[NSString stringWithFormat:@"Bluetooth state=%ld; waiting.", (long)central.state]];
            break;
    }
}

- (void)centralManager:(CBCentralManager *)central
  didDiscoverPeripheral:(CBPeripheral *)peripheral
      advertisementData:(NSDictionary<NSString *, id> *)advertisementData
                   RSSI:(NSNumber *)RSSI {
    (void)central;
    NSData *manufacturer = advertisementData[CBAdvertisementDataManufacturerDataKey];
    NSDictionary *fields = HRERecoveryFields(manufacturer);
    if (!fields) return; // Observation-only filter; no auto-selection.

    NSString *identifier = peripheral.identifier.UUIDString;
    if ([self.seen containsObject:identifier]) return;
    [self.seen addObject:identifier];

    HRERecoveryDevice *device = [HRERecoveryDevice new];
    device.identifier = identifier;
    device.name = advertisementData[CBAdvertisementDataLocalNameKey] ?: @"(no local name)";
    device.rssi = RSSI ?: @0;
    device.recoveryFields = fields;
    [self.delegate scannerDidDiscoverDevice:device];
    [self.delegate scannerDidUpdateStatus:[NSString stringWithFormat:@"Found %lu Nearby Recovery candidate(s).",
                                           (unsigned long)self.seen.count]];
}

@end
