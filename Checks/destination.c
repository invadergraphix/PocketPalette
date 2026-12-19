// Simulate CoreMIDI topology only. No client creation or hardware communication.
#include <CoreMIDI/CoreMIDI.h>
#include <assert.h>
#include <stdio.h>
static int second, missing;
static OSStatus label(MIDIObjectRef ep, CFStringRef key, CFStringRef *value){
    *value=CFRetain(ep==1 ? CFSTR("SMC-PAD Pocket Private") : CFSTR("SMC-PAD Pocket Master"));
    return 0;
}
static OSStatus mockEntity(MIDIEndpointRef ep, MIDIEntityRef *value){
    *value=ep;
    return missing ? -1 : 0;
}
static OSStatus mockDevice(MIDIEntityRef e, MIDIDeviceRef *value){
    *value=second && e==2 ? 8 : 7;
    return 0;
}
#define MIDIGetNumberOfSources() 2
#define MIDIGetNumberOfDestinations() 2
#define MIDIGetSource(i) ((i)+1)
#define MIDIGetDestination(i) ((i)+1)
#define MIDIObjectGetStringProperty label
#define MIDIEndpointGetEntity mockEntity
#define MIDIEntityGetDevice mockDevice
#include "../Sources/PadMIDI/Device.c"
int main(void){
    dest=1;
    connectedDevice=uniquePocket();
    assert(connectedDevice==7 && safeDestination());
    watchedDest=dest;
    MIDIObjectAddRemoveNotification event={.messageID=kMIDIMsgObjectRemoved,.child=42};
    topologyChanged((const MIDINotification *)&event,NULL);
    assert(!pad_disconnected());
    event.child=dest;
    topologyChanged((const MIDINotification *)&event,NULL);
    assert(pad_disconnected() && !safeDestination());
    removed=0;
    second=1;
    assert(!safeDestination());
    second=0;
    missing=1;
    assert(!safeDestination());
    missing=0;
    connectedDevice=8;
    assert(!safeDestination());
    assert(knownNote(0));
    fields[0][3]=100;
    assert(!knownNote(0));
    fields[0][3]=0;
    fields[0][0]=1;
    assert(!knownNote(0));
    puts("PASS simulated destination, ambiguity, missing entity, changed device, invalid note");
}
