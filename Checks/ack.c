// Offline check of the production CoreMIDI parser. Does not create a MIDI client.
#include <assert.h>
#include "../Sources/PadMIDI/Device.c"
static void feed(uint8_t *bytes,int n){
    MIDIPacketList list;
    MIDIPacket *p=MIDIPacketListInit(&list);
    assert(MIDIPacketListAdd(&list,sizeof list,p,0,n,bytes));
    receive(&list,NULL,NULL);
}
int main(void){
    uint8_t ack[]={240,0,50,1,8,0,0,0,0,127,1,247};
    feed(ack,sizeof ack);
    assert(!done);
    awaitingSave=1;
    ack[5]=1;
    feed(ack,sizeof ack);
    assert(!done);
    ack[5]=0;
    feed(ack,5);
    assert(!done);
    feed(ack+5,sizeof ack-5);
    assert(done);
    return 0;
}
