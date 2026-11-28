#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

NSDictionary<NSString *, id> * _Nullable HRERecoveryFields(NSData *data);
BOOL HREReviewedConfig(id _Nullable config);
BOOL HREAllowedBusinessMessage(id _Nullable eventID, id _Nullable message);
NSArray<NSString *> *HREMissingSetupKitSelectors(void);
int HRERunOfflineSelfTests(void);
int HRECheckSetupKitMetadata(void);

NS_ASSUME_NONNULL_END
