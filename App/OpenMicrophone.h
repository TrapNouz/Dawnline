#import <AVFAudio/AVFAudio.h>

NS_ASSUME_NONNULL_BEGIN

/// Starts to hand over what the microphone hears, some five pieces a second. NO when it can't be had right now.
BOOL openMicrophone(AVAudioEngine *engine, AVAudioNodeTapBlock take);
void closeMicrophone(AVAudioEngine *engine);

NS_ASSUME_NONNULL_END
