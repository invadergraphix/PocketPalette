// Offline transport. No CoreMIDI symbols or hardware access.
#include "PadMIDI.h"
#include <stdio.h>
#include <assert.h>
#include <string.h>
enum { presetSize=2931,bankOffset=2928 };
static uint8_t memory[4*2931];
static int slot=23, writes, fail, dropAfter;
static int current(void){return 23;}
static int fetch(int a,int pos,int n,uint8_t *out){
    assert(a==5 && pos>=0 && pos+n<=sizeof memory && n>0 && n<=8);
    if(dropAfter && writes>=dropAfter)return 0;
    memcpy(out,memory+pos,n);
    return 1;
}
static int transmit(int a,int pos,int n,const uint8_t *data){
    assert(a==5 && pos>=0 && pos<2912 && pos%26==1 && n==8);
    writes++;
    if(!fail)memcpy(memory+pos,data,n);
    return 1;
}
static int usleep(unsigned n){return 0;}
#include "../Sources/PadMIDI/Preset.inc"
int main(int argc,char **argv){
    assert(argc==5);
    for(int i=0;i<4;i++){
        FILE *f=fopen(argv[i+1],"rb");
        assert(f && fread(memory+i*2931,1,2931,f)==2931 && fgetc(f)==EOF);
        fclose(f);
        assert(pad_valid(memory+i*2931,2931));
    }
    uint8_t initial[sizeof memory],copy[2931],bad[2931];
    memcpy(initial,memory,sizeof memory);
    memcpy(copy,memory+3*2931,2931);
    copy[2]=60;
    memcpy(bad,copy,2931);
    bad[1]=16;
    assert(!pad_valid(bad,2931) && !pad_valid(copy,2930));
    assert(pad_restore_notes(0,initial,bad,2931)<0 && !writes);
    assert(pad_restore_notes(0,initial,copy,2931)==0 && writes>0);
    assert(!memcmp(memory,copy,2912));
    assert(!memcmp(memory+2912,initial+2912,sizeof memory-2912));
    assert(pad_restore_notes(0,initial,copy,2931)<0);
    memcpy(bad,memory,2931);
    assert(!pad_restore_notes(0,bad,initial,2931));
    assert(!memcmp(memory,initial,sizeof memory));
    // Disconnect after an accepted write, before its readback.
    memcpy(copy,initial,2931);
    for(int i=0;i<112;i++)copy[26*i+5]^=1;
    for(int cut=1;cut<=112;cut++){
        writes=0;
        dropAfter=cut;
        assert(pad_restore_notes(0,initial,copy,2931)<0 && slot<0);
        assert(writes==cut && !memcmp(memory,copy,cut*26));
        assert(!memcmp(memory+cut*26,initial+cut*26,sizeof memory-cut*26));
        dropAfter=0;
        assert(pad_restore_notes(0,initial,copy,2931)<0 && writes==cut);
        slot=23;
        assert(pad_snapshot(0,bad,2931)==2931);
        assert(!pad_restore_notes(0,bad,initial,2931));
        assert(!memcmp(memory,initial,sizeof memory));
    }
    puts("PASS 112 disconnect points: stop, no retry, explicit recovery");
    fail=1;
    assert(pad_restore_notes(0,initial,copy,2931)<0 && slot<0);
    puts("PASS offline copy, restore, stale snapshot, invalid input, failed write");
}
