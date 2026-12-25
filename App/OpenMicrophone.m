#import "OpenMicrophone.h"

// When the microphone changes in the wrong moment (a phone call, headphones), iOS does not return an error: it throws, which ends the app.
// Swift can't catch that. This is the only reason for this file.

BOOL openMicrophone(AVAudioEngine *engine, AVAudioNodeTapBlock take) {
    @try {
        // Without a format it takes the one the microphone has at this moment.
        [engine.inputNode installTapOnBus:0 bufferSize:8192 format:nil block:take];
        [engine prepare];
        return [engine startAndReturnError:nil];
    } @catch (NSException *problem) {
        return NO;
    }
}

void closeMicrophone(AVAudioEngine *engine) {
    @try {
        [engine.inputNode removeTapOnBus:0];
        [engine stop];
    } @catch (NSException *problem) {
    }
}
