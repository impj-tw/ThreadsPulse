#import <UIKit/UIKit.h>

@interface TPHUD : NSObject
+ (void)toast:(NSString *)text;
+ (void)bannerWithText:(NSString *)text symbol:(NSString *)symbol action:(NSString *)actionTitle
              position:(NSInteger)position handler:(void (^)(void))handler;
@end
