#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface HRERecoveryDevice : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) NSNumber *rssi;
@property (nonatomic, copy) NSDictionary<NSString *, id> *recoveryFields;
@end

NS_ASSUME_NONNULL_END
