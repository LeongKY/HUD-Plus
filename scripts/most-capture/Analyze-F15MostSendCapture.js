const fs = require('node:fs');
const { parseArgs } = require('node:util');

const { values: options, positionals: files } = parseArgs({
    allowPositionals: true,
    options: {
        help: { type: 'boolean', short: 'h' },
        'hud-node': { type: 'string', default: '0101' },
        details: { type: 'boolean' }
    }
});
if (options.help || files.length === 0) {
    console.log('Usage: node Analyze-F15MostSendCapture.js [--hud-node 0101] [--details] <capture.log or pcap> [...]');
    process.exit(options.help ? 0 : 2);
}
if (!/^(?:0x)?[0-9a-f]{1,4}$/i.test(options['hud-node'])) {
    console.error('Provide --hud-node as a 16-bit hexadecimal address.');
    process.exit(2);
}
const hudNode = Number.parseInt(options['hud-node'], 16);

function getCaptures(file) {
    const input = fs.readFileSync(file);
    if (/\.pcap$/i.test(file)) return [{ name: file, data: input }];
    return Array.from(input.toString('utf8').matchAll(/^BEGIN PCAP (\S+)\r?\n([\s0-9a-fA-F]+?)^END PCAP \1\r?$/gm),
        ([, name, hex]) => ({ name, data: Buffer.from(hex.replace(/\s/g, ''), 'hex') }));
}

function packetFlows(data) {
    const magic = data.subarray(0, 4).toString('hex');
    const endian = ['d4c3b2a1', '4d3cb2a1'].includes(magic) ? 'LE' : 'BE';
    if (!['d4c3b2a1', '4d3cb2a1', 'a1b2c3d4', 'a1b23c4d'].includes(magic) || data.length < 24) {
        throw new Error('Expected a classic pcap file');
    }
    const u32 = (offset) => data[`readUInt32${endian}`](offset);
    const link = u32(20) & 0xffff;
    const flows = new Map();
    let packets = 0;
    let shortened = 0;
    for (let offset = 24; offset < data.length;) {
        if (offset + 16 > data.length) throw new Error('Incomplete pcap packet header');
        const length = u32(offset + 8);
        if (length !== u32(offset + 12)) shortened++;
        const packet = data.subarray(offset + 16, offset + 16 + length);
        if (packet.length !== length) throw new Error('Incomplete pcap packet data');
        offset += 16 + length;
        packets++;

        let ip = 0;
        if (link === 0 || link === 108) ip = 4;
        else if (link === 1 && packet.length >= 14) {
            ip = 14;
            while (ip + 4 <= packet.length && [0x8100, 0x88a8].includes(packet.readUInt16BE(ip - 2))) ip += 4;
            if (packet.readUInt16BE(ip - 2) !== 0x0800) continue;
        } else if (link !== 12 && link !== 101) continue;
        if (packet.length < ip + 20 || packet[ip] >>> 4 !== 4) continue;
        const end = ip + packet.readUInt16BE(ip + 2);
        const transport = ip + 4 * (packet[ip] & 15);
        if (end > packet.length || end < transport + 8 || (packet.readUInt16BE(ip + 6) & 0x3fff)) continue;

        const protocol = packet[ip + 9];
        if (protocol !== 6 && protocol !== 17) continue;
        const start = protocol === 6 && end >= transport + 20 ? transport + 4 * (packet[transport + 12] >>> 4) : transport + 8;
        if (start >= end || (protocol === 6 && start < transport + 20)) continue;
        const src = `${Array.from(packet.subarray(ip + 12, ip + 16)).join('.')}:${packet.readUInt16BE(transport)}`;
        const dst = `${Array.from(packet.subarray(ip + 16, ip + 20)).join('.')}:${packet.readUInt16BE(transport + 2)}`;
        const key = `${protocol === 6 ? 'TCP' : 'UDP'} ${src} > ${dst}`;
        const flow = flows.get(key) || [];
        flow.push({ bytes: packet.subarray(start, end), seq: protocol === 6 ? packet.readUInt32BE(transport + 4) : null });
        flows.set(key, flow);
    }
    return { packets, shortened, flows };
}

function reassemble(packets) {
    if (packets[0].seq === null) return packets.map(({ bytes }) => bytes);
    const base = packets[0].seq;
    const sorted = packets.map(({ seq, bytes }) => ({ offset: (seq - base) | 0, bytes })).sort((a, b) => a.offset - b.offset);
    const streams = [];
    let chunks = [];
    let end = sorted[0].offset;
    for (const { offset, bytes } of sorted) {
        if (offset > end) {
            streams.push(Buffer.concat(chunks));
            chunks = [];
            end = offset;
        }
        const first = end - offset;
        if (first >= bytes.length) continue;
        chunks.push(bytes.subarray(first));
        end = offset + bytes.length;
    }
    streams.push(Buffer.concat(chunks));
    return streams;
}

function findHudMessages(bytes) {
    const messages = [];
    for (let at = 0; at + 32 <= bytes.length; at++) {
        if (bytes[at + 20] !== 0x82 || bytes[at + 21] !== 0) continue;
        const frameLength = bytes.readUInt32LE(at);
        const tx = bytes.readUInt32LE(at + 4);
        const kind = bytes.readUInt32LE(at + 8);
        if (frameLength < 28 || frameLength > 0xf000 + 28 || tx > 6 || ![1, 2].includes(kind)) continue;
        const dst = bytes.readUInt16LE(at + 16);
        const src = bytes.readUInt16LE(at + 18);
        const fn = bytes.readUInt16LE(at + 22);
        const op = bytes[at + 24];
        const direction = kind === 1 && dst === hudNode ? 'outgoing' : kind === 2 && src === hudNode ? 'reply' : null;
        if (!direction || (direction === 'outgoing' ? src : dst) < 0x2000 || (direction === 'outgoing' ? src : dst) > 0x20ff) continue;
        if (!((fn >= 0x200 && fn <= 0x24f) || (fn >= 0xc01 && fn <= 0xc0a))) continue;
        const length = frameLength - 28;
        const payload = bytes.subarray(at + 32, at + 32 + length);
        messages.push({ direction, src, dst, fn, op, tx, length, complete: payload.length === length, payload });
        at += 3 + ((frameLength + 3) & ~3);
    }
    return messages;
}

const allMessages = [];
let totalCaptures = 0;
for (const file of files) {
    for (const { name, data } of getCaptures(file)) {
        const { packets, shortened, flows } = packetFlows(data);
        totalCaptures++;
        console.log(`${name}: ${packets} packets, ${shortened} shortened, ${flows.size} payload-bearing flows`);
        for (const [flow, records] of flows) {
            const streams = reassemble(records);
            const messages = streams.flatMap(findHudMessages);
            const count = streams.reduce((sum, bytes) => sum + bytes.length, 0);
            console.log(`  ${flow}: ${count} bytes, ${messages.length} HUDTerminal header matches`);
            allMessages.push(...messages);
        }
    }
}
if (!totalCaptures) {
    console.error('No pcap files or embedded pcap copies found. Supply the pcap files from USB.');
    process.exit(2);
}

const outgoing = allMessages.filter((msg) => msg.direction === 'outgoing' && msg.complete);
const replies = allMessages.filter((msg) => msg.direction === 'reply' && msg.complete);
// The receive leg of this proxy uses destination 0x2000 for replies to several clients.
// Count exact payload echoes once each. Bitmap ACKs are shorter and need segment-specific correlation.
const echoCounts = new Map();
const echoKey = (msg) => `${msg.fn}/${msg.tx}/${msg.payload.toString('hex')}`;
for (const reply of replies.filter((msg) => msg.op === 13 && msg.length > 0)) {
    const key = echoKey(reply);
    echoCounts.set(key, (echoCounts.get(key) || 0) + 1);
}
const paired = outgoing.filter((request) => {
    if (request.op !== 6 || request.length === 0) return false;
    const key = echoKey(request);
    const count = echoCounts.get(key) || 0;
    if (count === 0) return false;
    echoCounts.set(key, count - 1);
    return true;
});
const hex = (value) => value.toString(16).toUpperCase().padStart(4, '0');
console.log(`Complete outgoing records: ${outgoing.length}; complete incoming records: ${replies.length}; exact ResultAck payload echoes: ${paired.length}`);
for (const list of [outgoing, replies]) {
    const counts = new Map();
    for (const msg of list) {
        const key = `${msg.direction} ${hex(msg.src)} > ${hex(msg.dst)} ${hex(msg.fn)} op ${msg.op.toString(16).toUpperCase()}`;
        const entry = counts.get(key) || { count: 0, max: 0 };
        entry.count++;
        entry.max = Math.max(entry.max, msg.length);
        counts.set(key, entry);
    }
    for (const [key, { count, max }] of counts) console.log(`  ${key}: ${count} records, max payload ${max} bytes`);
}
for (const msg of allMessages.filter(({ fn }) => fn === 0xc05).slice(0, 40)) {
    console.log(`  C05 ${msg.direction} ${hex(msg.src)} > ${hex(msg.dst)} payload ${msg.payload.length}/${msg.length} bytes`);
}
if (options.details) {
    for (const msg of allMessages) {
        const prefix = msg.payload.subarray(0, 16).toString('hex');
        const suffix = msg.payload.length > 16 ? '…' : '';
        console.log(`${msg.direction} ${hex(msg.src)} > ${hex(msg.dst)} fn=${hex(msg.fn)} op=${msg.op.toString(16)} tx=${msg.tx} len=${msg.length} ${prefix}${suffix}${msg.complete ? '' : ' (incomplete)'}`);
    }
}
