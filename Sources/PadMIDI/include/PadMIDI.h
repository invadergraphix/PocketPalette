#include <stdint.h>
// Serialize calls on a single worker queue. Negative results invalidate the session.
int pad_prepare(void);
int pad_connect(void);
int pad_color(int index);
int pad_apply(int index, int rgb);
// Read a bank without switching hardware. Returns the active hardware slot.
int pad_preview(int requested);
int pad_field(int index, int field);
int pad_settings(int index,int ch,int note,int low,int high,int led);
// Thread safe. Returns channel (zero based) * 128 + note, or -1.
int pad_take_hit(void);
int pad_bank(int preset);
int pad_activate(int target);
int pad_export(int preset, uint8_t *out, int capacity);
int pad_snapshot(int preset,uint8_t *out,int capacity);
int pad_valid(const uint8_t *data,int size);
int pad_restore_notes(int preset,const uint8_t *before,const uint8_t *source,int size);
int pad_persist(void);

// Worker queue topology check and thread-safe disconnect flag.
int pad_check_connection(void);
int pad_disconnected(void);
