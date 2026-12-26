#import <UIKit/UIKit.h>

// Author info (location / join date / new-account badge) shown next to names in the feed.
// Data comes from Threads' "About this profile" Bloks action, fetched one at a time with a
// delay, cached on disk, and paused for an hour when Threads signals a rate limit.
// Approach draws on lee-su-threads by meettomorrow (MIT); see ThirdPartyLicenses/lee-su-threads.txt

extern NSString *const TPAuthorInfoDidUpdateNotification; // userInfo @{ @"pk": pk }
extern void (^TPAuthorOpenProfile)(NSString *username);    // set by the tweak: opens @username in Threads

@interface TPAuthorInfo : NSObject
+ (BOOL)isBadgeView:(UIView *)view;                // the label with the author info
+ (BOOL)enabled;                                   // master switch on and at least one item on
+ (NSDictionary *)infoForPk:(NSString *)pk;        // cached @{ @"location", @"joined" } or nil
+ (void)requestPk:(NSString *)pk;                  // queue a fetch if not cached / not paused
+ (BOOL)isNewAccount:(NSString *)joined;           // joined within the last 2 months
+ (BOOL)isDefaultUsername:(NSString *)username;    // never changed from the sign-up default, e.g. camel.253044

+ (void)noteObjectSet:(id)objectSet source:(NSString *)source;
+ (void)noteUserSession:(id)session;
+ (void)noteService:(id)obj kind:(NSString *)kind;   // pando / consistency / analytics
+ (void)log:(NSString *)line;

+ (NSTimeInterval)pausedRemaining;
// Why it is paused: @"hour" / @"day" (the tweak's own request quota), @"errors" (failed reads in a
// row) or @"limit" (Threads asked to slow down); nil when not paused.
+ (NSString *)pausedKind;
+ (void)resume;
+ (void)clearCache;
// For settings backup: the cached authors that were read successfully and haven't expired,
// and merging a backup in (an entry replaces one that expires sooner). Returns how many merged.
+ (NSDictionary *)exportCache;
+ (NSInteger)importCache:(NSDictionary *)entries;
+ (NSUInteger)cachedCount;
+ (NSArray<NSDictionary *> *)allEntries;          // cached authors: pk, location / hidden, joined, number, u, n
+ (NSString *)flagForCountry:(NSString *)name;
+ (NSString *)countryCodeForName:(NSString *)name;   // "Việt Nam" / "Vietnam" / "越南" -> @"VN", or nil
+ (NSUInteger)sessionRequestCount;
+ (NSString *)diagnostics;

// Feed header integration: call from the header content view's layoutSubviews.
+ (void)layoutBadgeInHeader:(UIView *)contentView;
// Builds a sample badge once after launch, when the feed is still, so the first real one shown
// doesn't pay for the one-off work (measuring the font, first text with flags) mid-scroll.
+ (void)prewarmBadge;
// A feed post header's author and post: author, via (debug), code, mediaId (any may be missing).
+ (NSDictionary *)postInfoInHeader:(UIView *)contentView;
// The media ids of the post a thread page was opened for, by where the page keeps them. Usually all
// the same; empty when they can't be read.
+ (NSDictionary<NSString *, NSString *> *)postIdsOfThreadPage:(UIViewController *)page;
// The media id of a post in a feed's or thread page's list, or nil for anything else in it.
+ (NSString *)mediaIdOfListObject:(id)object;
// Whether a post (code and/or mediaId, as from postInfoInHeader:) is one of these media ids.
+ (BOOL)post:(NSDictionary *)post isOneOf:(NSArray<NSString *> *)mediaIds;
+ (NSString *)authorForPostCode:(NSString *)code;
+ (NSString *)usernameForPk:(NSString *)pk;
+ (NSString *)locationForUsername:(NSString *)username;   // cached country/region, or nil
+ (NSString *)pkForHeader:(UIView *)contentView;
+ (BOOL)isNewAccountForPk:(NSString *)pk;
+ (CGFloat)extraHeaderHeight;                     // added under the name in "own line" mode, else 0
+ (CGFloat)shareLineHeight;                       // the same line in a picture made for sharing, whichever mode is on
+ (BOOL)hasBadgeForPk:(NSString *)pk;             // whether there is anything to show for an author yet
// Composer (new post, reply, quote): whether a header's row was given the extra line, and whether a
// pk is the logged-in account.
+ (void)setHeader:(UIView *)contentView hasExtraLine:(BOOL)extra;
+ (BOOL)isOwnPk:(NSString *)pk;
// Whether a view is part of the post card Threads makes for sharing to an Instagram or Facebook story.
+ (BOOL)viewIsInShareCard:(UIView *)view;
// Notes that a collection view holds that card, once its rows give it away.
+ (void)markShareCard:(UICollectionView *)cv;
@end
