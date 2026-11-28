#import <Foundation/Foundation.h>
#import <CoreBluetooth/CoreBluetooth.h>
#import "HRERecoveryDevice.h"

NS_ASSUME_NONNULL_BEGIN

@protocol HREScannerDelegate <NSObject>
- (void)scannerDidUpdateStatus:(NSString *)status;
- (void)scannerDidDiscoverDevice:(HRERecoveryDevice *)device;
- (void)scannerDidStopWithFoundCount:(NSUInteger)count;
@end

@interface HREScanner : NSObject <CBCentralManagerDelegate>
@property (nonatomic, weak) id<HREScannerDelegate> delegate;
@property (nonatomic, readonly) BOOL scanning;
- (void)startScanForSeconds:(NSTimeInterval)seconds;
- (void)stopScan;
@end

NS_ASSUME_NONNULL_END
