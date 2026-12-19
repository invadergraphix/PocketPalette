int pad_snapshot(int preset,uint8_t *out,int capacity){
    if(!out || capacity<presetSize || slot<0 || preset<0 ||
       preset>=4 || current()!=slot)return -1;
    for(int pass=0;pass<2;pass++){
        for(int pos=0;pos<presetSize;pos+=8){
            uint8_t data[8];
            int n=presetSize-pos<8?presetSize-pos:8;
            if(!fetch(5,preset*presetSize+pos,n,data))return -1;
            if(pass && memcmp(out+pos,data,n))return -1;
            memcpy(out+pos,data,n);
        }
    }
    return current()==slot && out[bankOffset]<7 ? presetSize : -1;
}

int pad_valid(const uint8_t *data,int size){
    if(!data || size!=presetSize || data[bankOffset]>=7)return 0;
    for(int i=0;i<112;i++){
        const uint8_t *p=data+i*26;
        if(p[0]!=0 || p[1]>15 || p[2]>127 || p[3]>p[4] || p[4]>127)return 0;
        for(int j=9;j<26;j++)if(p[j])return 0;
    }
    return 1;
}

// Only copy the known Note fields; keep destination bank and trailer intact.
int pad_restore_notes(int preset,const uint8_t *before,const uint8_t *source,int size){
    uint8_t actual[presetSize], expected[presetSize];
    if(!pad_valid(before,size)||!pad_valid(source,size)||
       pad_snapshot(preset,actual,sizeof actual)!=presetSize ||
       memcmp(actual,before,presetSize))return -1;
    memcpy(expected,before,presetSize);
    for(int i=0;i<112;i++){
        int pos=i*26+1, addr=preset*presetSize+pos;
        uint8_t data[8];
        if(!memcmp(source+pos,before+pos,8))continue;
        if(current()!=slot || !fetch(5,addr-1,1,data) || data[0]!=0 ||
           !fetch(5,addr,8,data) || memcmp(data,before+pos,8) ||
           !transmit(5,addr,8,source+pos))return slot=-1;
        usleep(80000);
        if(!fetch(5,addr,8,data)||memcmp(data,source+pos,8))return slot=-1;
        memcpy(expected+pos,source+pos,8);
    }
    if(pad_snapshot(preset,actual,sizeof actual)!=presetSize ||
       memcmp(actual,expected,presetSize))return slot=-1;
    return 0;
}
