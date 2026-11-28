#import "HREGuiController.h"
#import <QuartzCore/QuartzCore.h>

@interface HREGuiController ()
@property (nonatomic, strong, readwrite) NSWindow *window;
@property (nonatomic, strong) HREScanner *scanner;
@property (nonatomic, strong) HRESetupSession *session;
@property (nonatomic, strong) NSMutableArray<HRERecoveryDevice *> *devices;
@property (nonatomic, strong) NSTextField *uuidField;
@property (nonatomic, strong) NSButton *scanButton;
@property (nonatomic, strong) NSButton *stopButton;
@property (nonatomic, strong) NSButton *eraseButton;
@property (nonatomic, strong) NSTextField *statusLabel;
@property (nonatomic, strong) NSTextView *logView;
@property (nonatomic, strong) NSTableView *tableView;
+ (NSColor *)yovaOrange;
+ (NSColor *)yovaWhite;
+ (NSColor *)yovaBlack;
- (NSAlert *)styledAlert;
- (NSTextField *)labelWithString:(NSString *)string;
- (void)styleButton:(NSButton *)button primary:(BOOL)primary;
- (NSAttributedString *)styledText:(NSString *)text color:(NSColor *)color;
- (void)log:(NSString *)line;
- (void)setStatus:(NSString *)status;
- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message;
- (void)promptTextWithTitle:(NSString *)title
                    message:(NSString *)message
                     secure:(BOOL)secure
                commitTitle:(NSString *)commitTitle
                    allowed:(BOOL (^)(NSString *text))allowed
                 completion:(void (^)(NSString * _Nullable text))completion;
@end

@implementation HREGuiController

+ (NSColor *)yovaOrange {
    return [NSColor colorWithCalibratedRed:0.98 green:0.50 blue:0.08 alpha:1.0];
}

+ (NSColor *)yovaWhite {
    return [NSColor whiteColor];
}

+ (NSColor *)yovaBlack {
    return [NSColor blackColor];
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _devices = [NSMutableArray array];
        _scanner = [HREScanner new];
        _scanner.delegate = self;
    }
    return self;
}

#pragma mark - Theme helpers

- (NSAlert *)styledAlert {
    NSAlert *alert = [NSAlert new];
    alert.appearance = [NSAppearance appearanceNamed:NSAppearanceNameVibrantDark];
    return alert;
}

- (NSTextField *)labelWithString:(NSString *)string {
    NSTextField *label = [[NSTextField alloc] initWithFrame:NSZeroRect];
    label.stringValue = string;
    label.bezeled = NO;
    label.drawsBackground = NO;
    label.editable = NO;
    label.selectable = NO;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    label.font = [NSFont systemFontOfSize:12];
    label.textColor = [[self class] yovaWhite];
    return label;
}

- (void)styleButton:(NSButton *)button primary:(BOOL)primary {
    button.bezeled = NO;
    button.wantsLayer = YES;
    button.layer.cornerRadius = 6.0;
    button.layer.borderWidth = 1.0;
    button.layer.borderColor = [[self class] yovaOrange].CGColor;
    button.layer.backgroundColor = (primary ? [[self class] yovaOrange] : [[self class] yovaBlack]).CGColor;
    button.contentTintColor = primary ? [[self class] yovaBlack] : [[self class] yovaOrange];
    button.font = [NSFont boldSystemFontOfSize:12];
}

- (NSAttributedString *)styledText:(NSString *)text color:(NSColor *)color {
    NSString *safeText = text ?: @"";
    return [[NSAttributedString alloc] initWithString:safeText attributes:@{
        NSForegroundColorAttributeName: color,
        NSFontAttributeName: [NSFont systemFontOfSize:12]
    }];
}

#pragma mark - UI construction

- (void)buildUI {
    NSRect frame = NSMakeRect(0, 0, 720, 560);
    self.window = [[NSWindow alloc] initWithContentRect:frame
                                              styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                        NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    self.window.title = @"Yova Flash — Nearby Recovery EACS";
    self.window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameVibrantDark];
    self.window.backgroundColor = [[self class] yovaBlack];
    self.window.contentView.wantsLayer = YES;
    self.window.contentView.layer.backgroundColor = [[self class] yovaBlack].CGColor;
    self.window.delegate = self;
    [self.window center];

    NSView *content = self.window.contentView;

    NSTextField *intro = [self labelWithString:@"YOVA FLASH — NEARBY RECOVERY EACS\nScan, select a BLE UUID, confirm twice, then erase."];
    intro.frame = NSMakeRect(16, 516, 688, 36);
    intro.autoresizingMask = NSViewWidthSizable;
    intro.textColor = [[self class] yovaOrange];
    intro.font = [NSFont boldSystemFontOfSize:12];
    [content addSubview:intro];

    NSTextField *uuidLabel = [self labelWithString:@"Target UUID:"];
    uuidLabel.frame = NSMakeRect(16, 484, 92, 22);
    [content addSubview:uuidLabel];

    self.uuidField = [[NSTextField alloc] initWithFrame:NSMakeRect(112, 482, 352, 24)];
    self.uuidField.attributedPlaceholderString = [[NSAttributedString alloc] initWithString:@"Click a scanned device or paste UUID"
                                                                                  attributes:@{NSForegroundColorAttributeName: [[self class] yovaWhite]}];
    self.uuidField.backgroundColor = [[self class] yovaBlack];
    self.uuidField.textColor = [[self class] yovaWhite];
    self.uuidField.wantsLayer = YES;
    self.uuidField.layer.cornerRadius = 5.0;
    self.uuidField.layer.borderWidth = 1.0;
    self.uuidField.layer.borderColor = [[self class] yovaOrange].CGColor;
    self.uuidField.autoresizingMask = NSViewWidthSizable;
    [content addSubview:self.uuidField];

    self.scanButton = [NSButton buttonWithTitle:@"Scan" target:self action:@selector(onScanClicked:)];
    self.scanButton.frame = NSMakeRect(472, 478, 100, 30);
    self.scanButton.autoresizingMask = NSViewMinXMargin;
    [self styleButton:self.scanButton primary:NO];
    [content addSubview:self.scanButton];

    self.stopButton = [NSButton buttonWithTitle:@"Stop" target:self action:@selector(onStopClicked:)];
    self.stopButton.frame = NSMakeRect(580, 478, 100, 30);
    self.stopButton.autoresizingMask = NSViewMinXMargin;
    [self styleButton:self.stopButton primary:NO];
    [content addSubview:self.stopButton];

    self.tableView = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 680, 220)];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 22;
    self.tableView.usesAlternatingRowBackgroundColors = NO;
    self.tableView.backgroundColor = [[self class] yovaBlack];
    self.tableView.selectionHighlightStyle = NSTableViewSelectionHighlightStyleSourceList;
    NSArray<NSString *> *identifiers = @[@"uuid", @"name", @"rssi"];
    NSArray<NSString *> *titles = @[@"BLE UUID", @"Name", @"RSSI"];
    NSArray<NSNumber *> *widths = @[@370, @220, @80];
    for (NSUInteger i = 0; i < identifiers.count; i++) {
        NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:identifiers[i]];
        column.title = titles[i];
        column.width = widths[i].unsignedIntegerValue;
        NSTableHeaderCell *headerCell = column.headerCell;
        headerCell.textColor = [[self class] yovaWhite];
        headerCell.font = [NSFont boldSystemFontOfSize:11];
        [self.tableView addTableColumn:column];
    }
    NSScrollView *tableScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(16, 252, 688, 216)];
    tableScroll.documentView = self.tableView;
    tableScroll.hasVerticalScroller = YES;
    tableScroll.autohidesScrollers = YES;
    tableScroll.drawsBackground = YES;
    tableScroll.backgroundColor = [[self class] yovaBlack];
    tableScroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [content addSubview:tableScroll];

    NSScrollView *logScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(16, 62, 688, 176)];
    self.logView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 680, 176)];
    self.logView.editable = NO;
    self.logView.richText = NO;
    self.logView.font = [NSFont userFixedPitchFontOfSize:11];
    self.logView.backgroundColor = [[self class] yovaBlack];
    self.logView.textColor = [[self class] yovaWhite];
    self.logView.insertionPointColor = [[self class] yovaOrange];
    logScroll.documentView = self.logView;
    logScroll.hasVerticalScroller = YES;
    logScroll.autohidesScrollers = YES;
    logScroll.drawsBackground = YES;
    logScroll.backgroundColor = [[self class] yovaBlack];
    logScroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [content addSubview:logScroll];

    self.statusLabel = [self labelWithString:@"Ready. Scan for a device or enter a Target UUID, then click Erase."];
    self.statusLabel.frame = NSMakeRect(16, 26, 470, 24);
    self.statusLabel.autoresizingMask = NSViewWidthSizable;
    [content addSubview:self.statusLabel];

    self.eraseButton = [NSButton buttonWithTitle:@"Erase Device..." target:self action:@selector(onEraseClicked:)];
    self.eraseButton.frame = NSMakeRect(548, 20, 152, 32);
    self.eraseButton.autoresizingMask = NSViewMinXMargin;
    [self styleButton:self.eraseButton primary:YES];
    [content addSubview:self.eraseButton];

    [self log:@"Yova Flash ready. No UUID authorization list. No device has been contacted."];
}

#pragma mark - Logging

- (void)log:(NSString *)line {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateFormat = @"HH:mm:ss";
    NSString *stamp = [formatter stringFromDate:[NSDate date]];
    NSString *entry = [NSString stringWithFormat:@"[%@] %@\n", stamp, line];
    dispatch_async(dispatch_get_main_queue(), ^{
        NSRange end = self.logView.string.length ? NSMakeRange(self.logView.string.length, 0) : NSMakeRange(0, 0);
        [self.logView replaceCharactersInRange:end withString:entry];
        [self.logView scrollRangeToVisible:NSMakeRange(self.logView.string.length, 0)];
    });
}

- (void)setStatus:(NSString *)status {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.statusLabel.stringValue = status;
    });
    [self log:status];
}

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
    NSAlert *alert = [self styledAlert];
    alert.messageText = title;
    alert.informativeText = message;
    [alert addButtonWithTitle:@"OK"];
    [alert beginSheetModalForWindow:self.window completionHandler:nil];
}

#pragma mark - Actions

- (void)onScanClicked:(id)sender {
    (void)sender;
    if (self.session) {
        [self showAlertWithTitle:@"Busy" message:@"An erase session is still running."];
        return;
    }
    [self.devices removeAllObjects];
    [self.tableView reloadData];
    [self setStatus:@"Scanning..."];
    [self.scanner startScanForSeconds:20];
}

- (void)onStopClicked:(id)sender {
    (void)sender;
    [self.scanner stopScan];
}

- (void)onEraseClicked:(id)sender {
    (void)sender;
    if (self.session) {
        [self showAlertWithTitle:@"Busy" message:@"An erase session is still running."];
        return;
    }
    NSString *uuid = [self.uuidField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![[NSUUID alloc] initWithUUIDString:uuid]) {
        [self showAlertWithTitle:@"Invalid UUID" message:@"Enter a valid BLE UUID from the scan list."];
        return;
    }

    NSAlert *first = [self styledAlert];
    first.messageText = @"Yova Flash: Device Will Be Erased (1/2)";
    first.informativeText = [NSString stringWithFormat:@"This will ERASE ALL CONTENT AND SETTINGS on %@.\nAll user data will be permanently deleted. Activation Lock is NOT bypassed.", uuid];
    [first addButtonWithTitle:@"Continue"];
    [first addButtonWithTitle:@"Cancel"];
    __weak typeof(self) weakSelf = self;
    [first beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        if (response != NSAlertFirstButtonReturn) {
            [weakSelf log:@"Cancelled before confirmation."];
            return;
        }
        [weakSelf showFinalConfirmationForUUID:uuid];
    }];
}

- (void)showFinalConfirmationForUUID:(NSString *)uuid {
    __weak typeof(self) weakSelf = self;
    [self promptTextWithTitle:@"Yova Flash: Type ERASE to Confirm (2/2)"
                      message:[NSString stringWithFormat:@"The device (%@) WILL BE ERASED as soon as you enter its 6-digit code and the configuration matches.", uuid]
                       secure:NO
                  commitTitle:@"Erase Device"
                      allowed:^BOOL(NSString *text) { return [text isEqualToString:@"ERASE"]; }
                   completion:^(NSString *text) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (!text) {
            [self log:@"Confirmation failed: you must type ERASE exactly. No erase started."];
            return;
        }
        HRESetupSession *session = [[HRESetupSession alloc] initWithUUID:uuid delegate:self];
        self.session = session;
        [self log:[NSString stringWithFormat:@"Starting guarded EACS session for %@...", uuid]];
        [session start];
    }];
}

- (void)promptTextWithTitle:(NSString *)title
                    message:(NSString *)message
                     secure:(BOOL)secure
                commitTitle:(NSString *)commitTitle
                    allowed:(BOOL (^)(NSString *text))allowed
                 completion:(void (^)(NSString * _Nullable text))completion {
    NSAlert *alert = [self styledAlert];
    alert.messageText = title;
    alert.informativeText = message;
    [alert addButtonWithTitle:commitTitle];
    [alert addButtonWithTitle:@"Cancel"];
    NSTextField *field = secure ? [NSSecureTextField new] : [NSTextField new];
    [field setFrame:NSMakeRect(0, 0, 320, 24)];
    field.backgroundColor = [[self class] yovaBlack];
    field.textColor = [[self class] yovaWhite];
    field.wantsLayer = YES;
    field.layer.cornerRadius = 5.0;
    field.layer.borderWidth = 1.0;
    field.layer.borderColor = [[self class] yovaOrange].CGColor;
    alert.accessoryView = field;
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        NSString *value = response == NSAlertFirstButtonReturn ? field.stringValue : nil;
        if (value && !allowed(value)) {
            completion(nil);
            return;
        }
        completion(value);
    }];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.window makeFirstResponder:field];
    });
}

#pragma mark - Table data source

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    (void)tableView;
    return self.devices.count;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    (void)tableView;
    if (row < 0 || (NSUInteger)row >= self.devices.count) return @"";
    HRERecoveryDevice *device = self.devices[(NSUInteger)row];
    if ([column.identifier isEqualToString:@"uuid"]) return [self styledText:device.identifier color:[[self class] yovaOrange]];
    if ([column.identifier isEqualToString:@"name"]) return [self styledText:device.name color:[[self class] yovaWhite]];
    if ([column.identifier isEqualToString:@"rssi"]) return [self styledText:[NSString stringWithFormat:@"%@ dBm", device.rssi] color:[[self class] yovaWhite]];
    return @"";
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    (void)notification;
    NSInteger row = self.tableView.selectedRow;
    if (row >= 0 && (NSUInteger)row < self.devices.count) {
        self.uuidField.stringValue = self.devices[(NSUInteger)row].identifier;
    }
}

#pragma mark - Scanner delegate

- (void)scannerDidUpdateStatus:(NSString *)status {
    [self setStatus:status];
}

- (void)scannerDidDiscoverDevice:(HRERecoveryDevice *)device {
    [self.devices addObject:device];
    [self.tableView reloadData];
    [self log:[NSString stringWithFormat:@"Candidate %@ (%@ dBm) - identity unconfirmed; verify on device screen.",
               device.identifier, device.rssi]];
}

- (void)scannerDidStopWithFoundCount:(NSUInteger)count {
    [self setStatus:[NSString stringWithFormat:@"Scan stopped. Found %lu candidate(s).", (unsigned long)count]];
}

#pragma mark - Session delegate

- (void)setupSession:(HRESetupSession *)session didChangeStatus:(NSString *)status {
    (void)session;
    [self setStatus:status];
}

- (void)setupSessionNeedsPairingCode:(HRESetupSession *)session {
    __weak typeof(self) weakSelf = self;
    [self promptTextWithTitle:@"Enter 6-Digit Pairing Code"
                      message:@"Type the 6-digit code displayed on the device screen:"
                       secure:YES
                  commitTitle:@"Submit"
                      allowed:^BOOL(NSString *text) {
        NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
        return text.length == 6 && [text rangeOfCharacterFromSet:nonDigits].location == NSNotFound;
    }
                   completion:^(NSString * _Nullable text) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!text) {
            [session cancel];
            [self log:@"Pairing cancelled."];
            return;
        }
        [session submitPairingCode:text];
    }];
}

- (void)setupSession:(HRESetupSession *)session didFinish:(HRESessionStatus)status message:(NSString *)message {
    (void)session;
    [self log:message];
    NSString *title;
    switch (status) {
        case HRESessionStatusSuccess: title = @"SUCCESS"; break;
        case HRESessionStatusCancelled: title = @"STOPPED"; break;
        default: title = @"FAILED"; break;
    }
    [self setStatus:message];
    [self showAlertWithTitle:title message:message];
    self.session = nil;
}

#pragma mark - Window delegate

- (void)windowWillClose:(NSNotification *)notification {
    (void)notification;
    [self.scanner stopScan];
    [self.session cancel];
    self.session = nil;
}

@end
