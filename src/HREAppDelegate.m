#import "HREAppDelegate.h"

@implementation HREAppDelegate

- (void)applicationWillFinishLaunching:(NSNotification *)notification {
    (void)notification;
    NSMenu *mainMenu = [NSMenu new];
    NSMenuItem *appItem = [[NSMenuItem alloc] initWithTitle:@"" action:NULL keyEquivalent:@""];
    NSMenu *appMenu = [NSMenu new];
    [appMenu addItemWithTitle:@"About Yova Flash" action:@selector(showAbout:) keyEquivalent:@""];
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItemWithTitle:@"Quit Yova Flash" action:@selector(terminate:) keyEquivalent:@"q"];
    appItem.submenu = appMenu;
    [mainMenu addItem:appItem];
    [NSApp setMainMenu:mainMenu];
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    self.gui = [HREGuiController new];
    [self.gui buildUI];
    [self.gui.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    (void)sender;
    return YES;
}

- (void)showAbout:(id)sender {
    (void)sender;
    NSAlert *alert = [NSAlert new];
    alert.appearance = [NSAppearance appearanceNamed:NSAppearanceNameVibrantDark];
    alert.messageText = @"Yova Flash";
    alert.informativeText = @"Experimental Nearby Recovery tool. Uses macOS private SetupKit and sends one EACS command only after explicit confirmation, the on-screen pairing code, and a reviewed BasicConfig. No UUID authorization list, no firmware download, no activation-lock bypass, no automatic retry.";
    [alert addButtonWithTitle:@"OK"];
    [alert runModal];
}

@end
