#import <Foundation/Foundation.h>

// Debug log: what Debug Hints show, kept in a file so testers can send it after the fact.
// Lines are only written while Debug Hints is on (crash reasons always). The file survives relaunches and is trimmed
// to its newest part once it grows past a size cap.

#ifdef __cplusplus
extern "C" {
#endif

// One line: "MM-dd HH:mm:ss.SSS [tag] message". Safe from any thread; does nothing while Debug
// Hints is off.
void TPLogWrite(NSString *tag, NSString *message);

// Writes a separator with the plugin and Threads versions. Called once per launch.
void TPLogMarkLaunch(void);

// Records uncaught exceptions (name, reason, stack) even while Debug Hints is off. Call first in %ctor.
void TPLogInstallCrashHandler(void);

NSUInteger TPLogLineCount(void);
unsigned long long TPLogSize(void);
void TPLogClear(void);

// The file contents, waiting for pending writes first.
NSString *TPLogContents(void);

// Scrolling performance, while Debug Hints is on: time spent in the plugin's feed hooks and in the
// layouts they cause, with dropped frames, written as one "[perf]" line every 5 seconds of feed
// activity. Main thread only. Costs nothing measurable while Debug Hints is off.
typedef enum {
    TPPerfSize,            // our part of measuring a row (IGListAdapter sizeForItem)
    TPPerfCell,            // our part of handing out a cell (cellForItem: ads, filters, own line)
    TPPerfHeaderThreads,   // Threads' own layout of a post header row
    TPPerfHeaderOurs,      // our part of it (top-aligning the content for the own line)
    TPPerfNameThreads,     // Threads' own layout of the name line inside the header
    TPPerfBadge,           // placing the author info badge
    TPPerfBadgeText,       // building and measuring a badge's text (cache misses)
    TPPerfGrowRow,         // a row re-measured after being shown
    TPPerfGrowFlush,       // the batched re-measure of those rows
    TPPerfRelayout,        // a whole post asked to lay out again
    TPPerfInfoUpdate,      // author info arriving for someone
    TPPerfKindCount
} TPPerfKind;

extern BOOL gTPPerfOn;
void TPPerfAdd(TPPerfKind kind, uint64_t start);   // start from TPPerfStartTime()
void TPPerfCount(TPPerfKind kind);
uint64_t TPPerfStartTime(void);                     // 0 while off
void TPPerfStart(void);                             // once, from %ctor

typedef struct { TPPerfKind kind; uint64_t start; } TPPerfScope;
static inline void TPPerfScopeEnd(TPPerfScope *s) { if (s->start) TPPerfAdd(s->kind, s->start); }
// Times the rest of the enclosing block, whichever way it returns.
#define TP_PERF_SCOPE(k) __attribute__((cleanup(TPPerfScopeEnd), unused)) TPPerfScope _tpPerfScope = { (k), TPPerfStartTime() }

#ifdef __cplusplus
}
#endif
