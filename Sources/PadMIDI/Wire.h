#pragma once
#include <stdint.h>
#include <string.h>
static int address(int slot,int pad){
    return (slot/7)*2931 + ((slot%7)*16+pad)*26 + 5;
}
static int frame(uint8_t *dst,int area,int addr,int count,const uint8_t *payload){
    if(count<1 || count>8)return 0;
    uint8_t raw[24]={0,89,payload?34:35,payload?8+count:8,0,0,area,addr&255,addr>>8,0,0,count,0,0};
    int end=payload?14+count:14;
    if(payload) memcpy(raw+14,payload,count);
    raw[end]=255;
    for(int i=6;i<end;i++) raw[end]-=raw[i];
    int bits=0,n=0,v=0;
    dst[n++]=240;
    for(int i=0;i<=end;i++){
        v|=raw[i]<<bits; bits+=8;
        while(bits>=7){ dst[n++]=v&127; v>>=7; bits-=7; }
    }
    if(bits) dst[n++]=v;
    dst[n++]=247;
    return n;
}
static int decode(const uint8_t *src,int len,uint8_t *out){
    int bits=0,n=0,v=0;
    for(int i=0;i<len;i++){
        if(src[i]>127 || n>=24) return 0;
        v|=src[i]<<bits; bits+=7;
        if(bits>=8){out[n++]=v&255; v>>=8; bits-=8;}
    }
    return v?0:n;
}
static int matches(uint8_t *r,int size,int area,int addr,int count){
    // The checksum starts at byte 6, so match the complete reply prefix too.
    uint8_t header[]={0,89,35,8+count,0,0,area,addr&255,addr>>8,0,0,count,0,0};
    if(count<1 || count>8 || size!=15+count || memcmp(r,header,sizeof header)) return 0;
    uint8_t sum=0;
    for(int i=6;i<size;i++) sum+=r[i];
    return sum==255;
}

typedef struct { int status, key; } NoteStream;
static int noteByte(NoteStream *s, uint8_t c){
    if(c>=248)return -1;
    if(c>=128){
        s->status=(c&0xf0)==0x90 ? c : 0;
        s->key=-1;
    }else if(s->status){
        if(s->key<0)s->key=c;
        else{
            int key=s->key;
            s->key=-1;
            if(c)return (s->status&15)*128+key;
        }
    }
    return -1;
}

// Observed on the physical Pocket Private port during MidiSuite Save.
// The parser has already removed the SysEx delimiters.
static int saveAck(const uint8_t *wire,int length){
    static const uint8_t ack[]={0x00,0x32,0x01,0x08,0,0,0,0,0x7f,0x01};
    return length==sizeof ack && !memcmp(wire,ack,sizeof ack);
}

// MidiSuite 1.4.4 Save, captured twice via the isolated Private endpoint.
// Keep the zero-length transaction separate from normal parameter writes.
static const uint8_t saveRequest[]={
    0xf0,0x00,0x32,0x09,0x41,0x00,0x00,0x40,0x02,0x00,
    0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x7a,0x01,0xf7
};
