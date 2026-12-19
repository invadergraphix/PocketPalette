#include "../Sources/PadMIDI/Wire.h"
#include <assert.h>
int main(void){
    uint8_t read[]={240,0,50,13,65,0,0,0,2,0,0,0,0,0,1,0,0,115,1,247};
    uint8_t write[]={240,0,50,9,89,0,0,64,2,120,22,0,0,48,0,0,0,127,97,64,41,1,247};
    uint8_t buf[40], raw[24], rgb[]={255,48,48};
    assert(frame(buf,4,0,8,0)==sizeof read&&!memcmp(buf,read,sizeof read));
    assert(frame(buf,5,address(7,0),3,rgb)==sizeof write&&!memcmp(buf,write,sizeof write));
    for(int s=0;s<28;s++)for(int i=0;i<16;i++){
        int a=address(s,i);
        assert(a>=s/7*2931 && a+2<s/7*2931+2912);
        int n=frame(buf,5,a,3,rgb);
        int size=decode(buf+1,n-2,raw);
        assert(size==18 && raw[2]==34 && !memcmp(raw+14,rgb,3));
        raw[2]=35;
        assert(matches(raw,size,5,a,3));
        assert(!matches(raw,size,5,a+1,3));
        raw[14]^=1;
        assert(!matches(raw,size,5,a,3));
    }

    uint8_t values[]={15,127,0,127,0,255,96,255};
    for(int width=1;width<=8;width++){
        int n=frame(buf,5,11700,width,values);
        assert(decode(buf+1,n-2,raw)==15+width);
        assert(raw[2]==34 && raw[3]==8+width && raw[11]==width);
        assert(!memcmp(raw+14,values,width));
        raw[2]=35;
        assert(matches(raw,15+width,5,11700,width));
        for(int j=0;j<6;j++){
            raw[j]^=1;
            assert(!matches(raw,15+width,5,11700,width));
            raw[j]^=1;
        }
    }
    assert(!frame(buf,5,0,9,values));
    uint8_t expectedSave[]={0,89,34,8,0,0,5,0,0,0,0,0,0,0,250};
    assert(sizeof saveRequest==20 && saveRequest[0]==240 && saveRequest[19]==247);
    assert(decode(saveRequest+1,18,raw)==sizeof expectedSave);
    assert(!memcmp(raw,expectedSave,sizeof expectedSave));
    assert(!frame(buf,5,0,0,values));
    uint8_t ack[]={0,50,1,8,0,0,0,0,127,1};
    assert(saveAck(ack,sizeof ack));
    assert(!saveAck(ack,sizeof ack-1));
    for(int i=0;i<sizeof ack;i++){
        ack[i]^=1;
        assert(!saveAck(ack,sizeof ack));
        ack[i]^=1;
    }
    NoteStream notes={0};
    uint8_t events[]={0x99,36,0xf8,127,36,0,37,63,0x89,37,90,0xf0,12,1,0xf7};
    for(int i=0;i<sizeof events;i++){
        int expected=i==3?9*128+36:i==7?9*128+37:-1;
        assert(noteByte(&notes,events[i])==expected);
    }
}
