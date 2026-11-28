#import <AppKit/AppKit.h>
#import "HREAppDelegate.h"
#import "HREOfflineChecks.h"

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSArray<NSString *> *args = [NSProcessInfo processInfo].arguments;
        if ([args containsObject:@"--selftest"]) return HRERunOfflineSelfTests();
        if ([args containsObject:@"--check"]) return HRECheckSetupKitMetadata();

        HREAppDelegate *delegate = [HREAppDelegate new];
        [NSApplication sharedApplication].delegate = delegate;
        return NSApplicationMain(argc, argv);
    }
}
