// The main run loop held for a whole test process, from before its first test.
//
// The entry point `swift test` builds ends in the Swift runtime's `CFRunLoopRun(); exit(0)`, and AppKit stops the main
// run loop whenever an event is posted (a menu closing does, a button's performClick may): the process then ends with
// status 0, no summary and the rest of its tests never run. `MainLoopHold` runs the tests in a loop of its own inside
// that one, which a stop only sends round again, but only once a test that asks for it has begun: a test that posted
// an event before then ended the process (2026-11-29 and 2026-11-30, some six seconds into the app bundle's tests).
// This starts the same loop as the process loads, so it is there before any test runs; the process still ends as it
// should, the entry point calling `exit` when the tests finish.
#include <CoreFoundation/CoreFoundation.h>
#include "FTTestMainLoop.h"

static volatile int held = 0;

__attribute__((constructor)) static void ft_hold_main_loop(void) {
    // The first block the main run loop runs, before the entry point's first job: a block asked for in the same batch
    // after it would wait behind it for good, and none is asked for before the loop starts.
    CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
        held = 1;
        for (;;) (void)CFRunLoopRunInMode(kCFRunLoopDefaultMode, 1.0e6, false);
    });
    CFRunLoopWakeUp(CFRunLoopGetMain());
}

int ft_main_loop_held(void) { return held; }
