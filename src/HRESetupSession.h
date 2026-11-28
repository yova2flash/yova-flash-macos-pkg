#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, HRESessionStatus) {
    HRESessionStatusRunning = 0,
    HRESessionStatusSuccess,
    HRESessionStatusFailed,
    HRESessionStatusCancelled
};

@class HRESetupSession;

@protocol HRESetupSessionDelegate <NSObject>
- (void)setupSession:(HRESetupSession *)session didChangeStatus:(NSString *)status;
- (void)setupSessionNeedsPairingCode:(HRESetupSession *)session;
- (void)setupSession:(HRESetupSession *)session didFinish:(HRESessionStatus)status message:(NSString *)message;
@end

@interface HRESetupSession : NSObject
@property (nonatomic, weak) id<HRESetupSessionDelegate> delegate;
@property (nonatomic, copy, readonly) NSString *targetUUID;
- (instancetype)initWithUUID:(NSString *)uuid delegate:(id<HRESetupSessionDelegate>)delegate NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
- (void)start;
- (void)submitPairingCode:(NSString *)code;
- (void)cancel;
@end

NS_ASSUME_NONNULL_END
