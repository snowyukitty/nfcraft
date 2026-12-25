package best.tgs.cardwriter;

import java.util.Arrays;

/** An NTAG21x that remembers its bytes. Shared by tools/parity.sh and the activity tests. */
final class SimCard {
    final TagProfile p;
    final byte[] memory;
    final byte[] version;
    int writes;
    boolean nak;

    SimCard(TagProfile p, int serial) {
        this.p = p;
        memory = new byte[(p.dynamicLockPage + 5) * 4];
        version = new byte[]{0, 4, 4, 2, 1, 0, (byte) (p == TagProfile.NTAG213 ? 15 : p == TagProfile.NTAG215 ? 17 : 19), 3};
        byte[] head = {4, 17, 34, 0, 51, 68, 85, (byte) serial, 0, 0, 0, 0, (byte) 0xE1, 16, (byte) (p.capacity / 8), 0};
        head[3] = (byte) (0x88 ^ head[0] ^ head[1] ^ head[2]);
        head[8] = (byte) (head[4] ^ head[5] ^ head[6] ^ head[7]);
        System.arraycopy(head, 0, memory, 0, 16);
        byte[] blank = p == TagProfile.NTAG213 ? new byte[]{1, 3, (byte) 0xA0, 12, 52, 3, 0, (byte) 0xFE}
                : new byte[]{3, 0, (byte) 0xFE, 0};
        System.arraycopy(blank, 0, memory, 16, blank.length);
        memory[(p.dynamicLockPage + 1) * 4 + 3] = (byte) 0xFF;
    }

    byte[] area() { return Arrays.copyOfRange(memory, 16, 16 + p.capacity); }
    byte[] uid() { return new byte[]{memory[0], memory[1], memory[2], memory[4], memory[5], memory[6], memory[7]}; }

    byte[] answer(byte[] c) {
        int op = c[0] & 255, page = c.length > 1 ? c[1] & 255 : 0;
        if (op == 0x60) return version.clone();
        if (op == 0x30) return Arrays.copyOfRange(memory, page * 4, page * 4 + 16);
        if (op == 0x3A) return Arrays.copyOfRange(memory, page * 4, ((c[2] & 255) + 1) * 4);
        if (op != 0xA2) throw new AssertionError("Unexpected command");
        writes++;
        if (nak) return new byte[]{0};
        System.arraycopy(c, 2, memory, page * 4, 4);
        return new byte[]{0x0A};
    }
}
