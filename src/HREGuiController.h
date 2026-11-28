#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import "HREScanner.h"
#import "HRESetupSession.h"

NS_ASSUME_NONNULL_BEGIN

@interface HREGuiController : NSObject <NSTableViewDataSource, NSTableViewDelegate,
                                        HREScannerDelegate, HRESetupSessionDelegate, NSWindowDelegate>
@property (nonatomic, strong, readonly) NSWindow *window;
- (void)buildUI;
@end

NS_ASSUME_NONNULL_END
