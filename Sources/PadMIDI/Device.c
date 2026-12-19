#include <CoreFoundation/CoreFoundation.h>
#include "PadMIDI.h"
#include "Wire.h"
#include <CoreMIDI/CoreMIDI.h>
#include <pthread.h>
#include <stdatomic.h>
#include <time.h>
#include <unistd.h>
#include <strings.h>

static MIDIClientRef client;
static MIDIPortRef input,output;
static MIDIEndpointRef dest;
static int slot=-1, viewed=-1, colors[16];
static uint8_t fields[16][9];
static pthread_mutex_t lock=PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t arrived=PTHREAD_COND_INITIALIZER;
static int area,offset,count,used=-1,done,awaitingSave;
static uint8_t wire[40],reply[8];

static MIDIPortRef performance;
static NoteStream notes;
static int lastHit=-1;

int pad_take_hit(void){
    pthread_mutex_lock(&lock);
    int hit=lastHit;
    lastHit=-1;
    pthread_mutex_unlock(&lock);
    return hit;
}

static void listen(const MIDIPacketList *list,void *ctx,void *ref){
    pthread_mutex_lock(&lock);
    const MIDIPacket *p=list->packet;
    for(UInt32 i=0;i<list->numPackets;i++,p=MIDIPacketNext(p)){
        for(int j=0;j<p->length;j++){
            int hit=noteByte(&notes,p->data[j]);
            if(hit>=0)lastHit=hit;
        }
    }
    pthread_mutex_unlock(&lock);
}

static void receive(const MIDIPacketList *list,void *ctx,void *ref){
    pthread_mutex_lock(&lock);
    const MIDIPacket *p=list->packet;
    for(UInt32 i=0;i<list->numPackets;i++,p=MIDIPacketNext(p)){
        for(int j=0;j<p->length;j++){
            uint8_t c=p->data[j];
            if(c>=248) continue;
            if(c==240){used=0;continue;}
            if(used<0) continue;
            if(c==247){
                uint8_t raw[24];
                int size=decode(wire,used,raw);
                if(awaitingSave && !done && saveAck(wire,used)){
                    done=1;
                    pthread_cond_signal(&arrived);
                }
                if(!done && count && matches(raw,size,area,offset,count)){
                    memcpy(reply,raw+14,count); done=1;
                    pthread_cond_signal(&arrived);
                }
                used=-1;
            }else if(used<40) wire[used++]=c;
            else used=-1;
        }
    }
    pthread_mutex_unlock(&lock);
}
// CoreMIDI may reuse endpoint refs after a quick unplug/replug.
static _Atomic MIDIObjectRef watchedDevice, watchedDest;
static atomic_int removed;
static void topologyChanged(const MIDINotification *note, void *context){
    if(note->messageID!=kMIDIMsgObjectRemoved)return;
    MIDIObjectRef child=((const MIDIObjectAddRemoveNotification *)note)->child;
    if(child && (child==watchedDest || child==watchedDevice))removed=1;
}
int pad_disconnected(void){return removed;}

static int sendBytes(const uint8_t *bytes,int len){
    MIDIPacketList list;
    MIDIPacket *p=MIDIPacketListInit(&list);
    return !removed && len>0 && MIDIPacketListAdd(&list,sizeof list,p,0,len,bytes) && MIDISend(output,dest,&list)==0;
}
static int safeDestination(void);
static int transmit(int a,int addr,int n,const uint8_t *payload){
    if(payload && !safeDestination())return 0;
    uint8_t bytes[40];
    int len=frame(bytes,a,addr,n,payload);
    return sendBytes(bytes,len);
}
static int fetch(int a,int addr,int n,uint8_t *data){
    pthread_mutex_lock(&lock);
    area=a;offset=addr;count=n;used=-1;done=0;
    pthread_mutex_unlock(&lock);
    int sent=transmit(a,addr,n,NULL);
    struct timespec deadline;
    clock_gettime(CLOCK_REALTIME,&deadline);deadline.tv_sec++;
    pthread_mutex_lock(&lock);
    while(sent && !done && !pthread_cond_timedwait(&arrived,&lock,&deadline)){}
    int ok=sent && done;
    if(ok) memcpy(data,reply,n);
    count=0;
    pthread_mutex_unlock(&lock);
    return ok;
}
static int current(void){
    uint8_t globals[8],bank;
    if(!fetch(4,0,8,globals)||globals[7]>3) return -1;
    if(!fetch(5,2931*globals[7]+2928,1,&bank)||bank>6) return -1;
    return globals[7]*7+bank;
}
static int named(MIDIEndpointRef e,const char *suffix){
    CFStringRef str=NULL;
    if(MIDIObjectGetStringProperty(e,kMIDIPropertyDisplayName,&str)||!str) return 0;
    char name[256];
    int ok=CFStringGetCString(str,name,sizeof name,kCFStringEncodingUTF8)
        && strcasestr(name,"SMC-PAD Pocket") && (!*suffix || strcasestr(name,suffix));
    CFRelease(str);
    return ok;
}
// Master and Private may both exist, but must belong to one device.
static MIDIDeviceRef connectedDevice;
static MIDIDeviceRef uniquePocket(void){
    MIDIDeviceRef found=0;
    for(int out=0;out<2;out++){
        ItemCount count=out?MIDIGetNumberOfDestinations():MIDIGetNumberOfSources();
        for(ItemCount i=0;i<count;i++){
            MIDIEndpointRef ep=out?MIDIGetDestination(i):MIDIGetSource(i);
            if(!named(ep,""))continue;
            MIDIEntityRef entity=0;
            MIDIDeviceRef device=0;
            if(MIDIEndpointGetEntity(ep,&entity)||!entity||
               MIDIEntityGetDevice(entity,&device)||!device||
               (found && found!=device))return 0;
            found=device;
        }
    }
    return found;
}
static int safeDestination(void){
    MIDIEntityRef entity=0;
    MIDIDeviceRef device=0;
    return !removed && connectedDevice && uniquePocket()==connectedDevice &&
           !MIDIEndpointGetEntity(dest,&entity) && entity &&
           !MIDIEntityGetDevice(entity,&device) && device==connectedDevice;
}
int pad_check_connection(void){
    if(slot<0 || !safeDestination()){removed=1;return 0;}
    return 1;
}
int pad_preview(int requested){
    int active=current();
    slot=viewed=-1;
    if(active<0 || requested < -1 || requested>=28)return -1;
    int target=requested<0 ? active : requested;
    for(int i=0;i<16;i++){
        int addr=address(target,i);
        uint8_t *b=fields[i];
        if(!fetch(5,addr-5,5,b) || !fetch(5,addr,4,b+5))return -1;
        colors[i]=b[5]*65536+b[6]*256+b[7];
    }
    if(current()!=active)return -1;
    viewed=target;
    return slot=active;
}
int pad_field(int i,int f){
    return viewed>=0 && i>=0 && i<16 && f>=0 && f<9 ? fields[i][f] : -1;
}
static void monitor(MIDIEntityRef entity){
    MIDIDeviceRef device=0;
    if(MIDIEntityGetDevice(entity,&device)||!device)return;
    for(ItemCount i=0;i<MIDIDeviceGetNumberOfEntities(device);i++){
        MIDIEntityRef e=MIDIDeviceGetEntity(device,i);
        for(ItemCount j=0;j<MIDIEntityGetNumberOfSources(e);j++){
            MIDIEndpointRef src=MIDIEntityGetSource(e,j);
            if(!named(src,"Master"))continue;
            if(!MIDIInputPortCreate(client,CFSTR("Pad Notes"),listen,NULL,&performance))
                MIDIPortConnectSource(performance,src,NULL);
            return;
        }
    }
}
// The client receives topology notifications on its creating thread's run loop.
// The SwiftUI app prepares it on the main thread before dispatching MIDI work.
int pad_prepare(void){
    if(client)return 0;
    return MIDIClientCreate(CFSTR("Pocket Palette"),topologyChanged,NULL,&client)==0?0:-1;
}
int pad_connect(void){
    if(performance){MIDIPortDispose(performance);performance=0;}
    pthread_mutex_lock(&lock);
    notes=(NoteStream){0};
    lastHit=-1;
    pthread_mutex_unlock(&lock);
    slot=viewed=-1;
    if(input){MIDIPortDispose(input);input=0;}
    if(pad_prepare()!=0)return -1;
    if(!output && MIDIOutputPortCreate(client,CFSTR("Colors"),&output))return -1;
    watchedDevice=watchedDest=0;
    removed=0;
    connectedDevice=uniquePocket();
    watchedDevice=connectedDevice;
    if(!connectedDevice)return -1;
    const char *ports[]={"Private","Master"};
    for(int k=0;k<2;k++){
        MIDIEndpointRef src=0; dest=0;
        int ins=0,outs=0;
        for(ItemCount i=0;i<MIDIGetNumberOfSources();i++)
            if(named(MIDIGetSource(i),ports[k])){src=MIDIGetSource(i);ins++;}
        for(ItemCount i=0;i<MIDIGetNumberOfDestinations();i++)
            if(named(MIDIGetDestination(i),ports[k])){dest=MIDIGetDestination(i);outs++;}
        watchedDest=dest;
        if(ins>1||outs>1)return -1;
        if(ins!=1||outs!=1||!safeDestination())continue;
        MIDIEntityRef inEntity=0,outEntity=0;
        if(MIDIEndpointGetEntity(src,&inEntity)||MIDIEndpointGetEntity(dest,&outEntity)
            || !inEntity || inEntity!=outEntity)continue;
        if(MIDIInputPortCreate(client,CFSTR("Reply"),receive,NULL,&input))return -1;
        if(!MIDIPortConnectSource(input,src,NULL)){
            int s=pad_preview(-1);
            if(s>=0){monitor(inEntity);return s;}
        }
        MIDIPortDispose(input);input=0;
    }
    return -1;
}
int pad_color(int i){return slot>=0 && i>=0 && i<16?colors[i]:-1;}
static int unchanged(int i){
    uint8_t b[9];
    int base=address(slot,i)-5;
    return fetch(5,base,5,b) && fetch(5,base+5,4,b+5) && !memcmp(b,fields[i],9);
}

static int updateField(int i,int offset,const uint8_t *data,int n){
    if(!memcmp(fields[i]+offset,data,n))return 1;
    if(current()!=slot || !unchanged(i))return 0;
    if(!transmit(5,address(slot,i)-5+offset,n,data))return 0;
    usleep(80000);
    memcpy(fields[i]+offset,data,n);
    return unchanged(i) && current()==slot;
}

static int knownNote(int i){
    return i>=0 && i<16 && fields[i][0]==0 && fields[i][1]<16 &&
           fields[i][2]<128 && fields[i][3]<=fields[i][4] && fields[i][4]<128;
}
int pad_apply(int i,int rgb){
    if(slot<0||slot!=viewed||!knownNote(i)||rgb<0||rgb>0xffffff)return -1;
    uint8_t b[]={rgb>>16,(rgb>>8)&255,rgb&255};
    if(!updateField(i,5,b,3))return slot=-1;
    return colors[i]=rgb;
}

int pad_settings(int i,int ch,int note,int low,int high,int led){
    if(slot<0 || slot!=viewed || !knownNote(i) ||
       ch<1 || ch>16 || note<0 || note>127 || low<0 || high>127 ||
       low>high || led<0 || led>255)return -1;
    uint8_t values[]={ch-1,note,low,high}, light=led;
    // Separate ranges so the RGB bytes at 5...7 are never written.
    if(!updateField(i,1,values,4) || !updateField(i,8,&light,1))return slot=-1;
    return 0;
}

enum { presetSize=2931, bankOffset=2928 };

int pad_bank(int preset){
    uint8_t bank;
    if(slot<0 || preset<0 || preset>=4 ||
       !fetch(5,preset*presetSize+bankOffset,1,&bank) || bank>=7)return -1;
    return bank;
}

// Activate only the slot just previewed. Never issue the all-preset Save.
int pad_activate(int target){
    if(slot<0 || target!=viewed || target<0 || target>=28 || current()!=slot)
        return slot=-1;
    int preset=target/7;
    uint8_t p=preset,b=target%7;
    int oldBank=pad_bank(preset);
    if(oldBank<0)return slot=-1;
    if(slot/7!=preset){
        if(!transmit(4,7,1,&p))return slot=-1;
        usleep(150000);
        if(current()!=preset*7+oldBank)return slot=-1;
    }
    if(oldBank!=b){
        if(current()!=preset*7+oldBank ||
           !transmit(5,preset*presetSize+bankOffset,1,&b))return slot=-1;
        usleep(100000);
    }
    if(current()!=target || pad_preview(target)!=target)return slot=-1;
    return target;
}

int pad_export(int preset,uint8_t *out,int capacity){
    if(viewed<0 || preset!=viewed/7)return -1;
    return pad_snapshot(preset,out,capacity);
}

#include "Preset.inc"

// A write ACK has no request ID. Serialize, drain earlier replies with a
// fresh read, and never automatically retry a possibly successful commit.
int pad_persist(void){
    if(slot<0 || !named(dest,"Private") || current()!=slot)return -1;
    pthread_mutex_lock(&lock);
    used=-1;
    done=0;
    awaitingSave=1;
    pthread_mutex_unlock(&lock);
    int sent=safeDestination() && sendBytes(saveRequest,sizeof saveRequest);
    struct timespec deadline;
    clock_gettime(CLOCK_REALTIME,&deadline);
    deadline.tv_sec+=3;
    pthread_mutex_lock(&lock);
    while(sent && !done && !pthread_cond_timedwait(&arrived,&lock,&deadline)){}
    int ok=sent && done;
    awaitingSave=0;
    pthread_mutex_unlock(&lock);
    if(!ok)return slot=-1;
    usleep(250000);
    return 0;
}
