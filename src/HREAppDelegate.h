#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import "HREGuiController.h"

NS_ASSUME_NONNULL_BEGIN

@interface HREAppDelegate : NSObject <NSApplicationDelegate>
@property (nonatomic, strong) HREGuiController *gui;
- (void)showAbout:(id)sender;
@end

NS_ASSUME_NONNULL_END
