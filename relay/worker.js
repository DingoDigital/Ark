// Ark's mailbox: keeps sealed letters in order and hands them out. It has no key and can read none of them.
// How devices use it: docs/SYNC.md.   Put live: relay/deploy.sh
import {DurableObject} from 'cloudflare:workers';

const NOTE = 2048, ROOMS = 200, STAY = 10 * 60e3, LETTER = 1.5e6, POST = 8e6, ANSWER = 2e6, BOX = 500e6, BOXES = 20;
const no = (status, why) => new Response(why, {status});
const hash = async t => btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(t)))));

export default {
  async fetch(request, env) {
    const room = new URL(request.url).pathname.match(/^\/v1\/room\/([\w-]{43})\/([abc])$/);
    if (room) return env.DOOR.get(env.DOOR.idFromName('door')).fetch(request);
    const [, v, box, more] = new URL(request.url).pathname.split('/'), key = request.headers.get('authorization')?.match(/^Bearer ([\w-]{43})$/)?.[1];
    if (v !== 'v1' || !/^[\w-]{43}$/.test(box ?? '') || more !== undefined) return no(404, 'Nothing here.');
    if (!key) return no(401, 'No key.');
    if (Number(request.headers.get('content-length') ?? 0) > POST) return no(413, 'Too big.');
    return env.BOX.get(env.BOX.idFromName(box)).fetch(request);
  },
};

/** One family of devices. */
export class Box extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.sql = ctx.storage.sql;
    this.sql.exec('create table if not exists letters (n integer primary key autoincrement, body blob not null); create table if not exists about (epoch text not null, key text not null)');
  }

  async fetch(request) {
    const key = await hash(request.headers.get('authorization'));
    let about = this.sql.exec('select * from about').toArray()[0];
    if (!about) {
      // Strangers can't fill the account: only so many boxes are ever made.
      if (!await this.env.DOOR.get(this.env.DOOR.idFromName('door')).admit(this.ctx.id.toString())) return no(507, 'No room for another box.');
      about = this.sql.exec('select * from about').toArray()[0];
      if (!about) this.sql.exec('insert into about values (?, ?)', about = crypto.randomUUID(), key), about = {epoch: about, key};
    }
    if (about.key !== key) return no(403, 'Wrong key.');
    if (request.headers.get('upgrade') === 'websocket') {
      const [theirs, ours] = Object.values(new WebSocketPair());
      this.ctx.acceptWebSocket(ours);
      return new Response(null, {status: 101, webSocket: theirs});
    }
    if (request.method === 'POST') return this.post(new Uint8Array(await request.arrayBuffer()), about.epoch);
    if (request.method === 'GET') return this.after(Number(new URL(request.url).searchParams.get('after') ?? 0), about.epoch);
    if (request.method === 'DELETE') return this.clear((new URL(request.url).searchParams.get('n') ?? '').split(',').map(Number), about.epoch);
    return no(405, 'GET, POST or DELETE.');
  }

  // Body: each letter as its length (4 bytes, big end first) and itself.
  post(all, epoch) {
    if (all.length > POST) return no(413, 'Too big.');
    if (this.sql.databaseSize > BOX) return no(507, 'The box is full.');
    const view = new DataView(all.buffer), letters = [];
    for (let at = 0; at < all.length;) {
      const size = at + 4 <= all.length ? view.getUint32(at) : 0;
      if (!size || size > LETTER || at + 4 + size > all.length) return no(400, 'Not letters.');
      letters.push(all.slice(at + 4, at += 4 + size));
    }
    if (!letters.length) return no(400, 'No letters.');
    this.ctx.storage.transactionSync(() => { for (const l of letters) this.sql.exec('insert into letters (body) values (?)', l.buffer); });
    for (const s of this.ctx.getWebSockets()) try { s.send(String(this.newest())); } catch {}
    return new Response(null, {status: 204, headers: this.head(epoch)});
  }

  // Only recordings are ever taken out again, and they have a box of their own.
  clear(numbers, epoch) {
    if (numbers.length > 1000 || !numbers.every(n => Number.isSafeInteger(n) && n > 0)) return no(400, 'Which ones?');
    this.ctx.storage.transactionSync(() => { for (const n of numbers) this.sql.exec('delete from letters where n = ?', n); });
    return new Response(null, {status: 204, headers: this.head(epoch)});
  }

  // Answer: each letter as its number, its length and itself.
  after(n, epoch) {
    const parts = [];
    let size = 0;
    for (const {n: number, body} of this.sql.exec('select n, body from letters where n > ? order by n limit 500', Number.isSafeInteger(n) && n > 0 ? n : 0)) {
      if (parts.length && size + body.byteLength > ANSWER) break;
      const head = new DataView(new ArrayBuffer(8));
      head.setUint32(0, number), head.setUint32(4, body.byteLength);
      parts.push(head.buffer, body), size += body.byteLength;
    }
    return new Response(new Blob(parts), {headers: {...this.head(epoch), 'content-type': 'application/octet-stream'}});
  }

  newest() { return this.sql.exec('select coalesce(max(n), 0) as n from letters').one().n; }
  head(epoch) { return {'x-epoch': epoch, 'x-newest': String(this.newest()), 'cache-control': 'no-store'}; }
  webSocketMessage() {}
  webSocketClose(s, code) { try { s.close(code === 1005 || code === 1006 ? 1000 : code); } catch {} }
}

/** Counts the boxes, and holds the few sealed notes two devices leave each other while one joins (docs/SYNC.md). */
export class Door extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    ctx.storage.sql.exec('create table if not exists boxes (id text primary key); create table if not exists rooms (id text primary key, body blob not null, until integer not null)');
  }
  // Each place in a room is written once; after ten minutes it's gone.
  async fetch(request) {
    const [, , , room, slot] = new URL(request.url).pathname.split('/'), id = room + slot, sql = this.ctx.storage.sql, now = Date.now(), head = {'cache-control': 'no-store'};
    if (request.method === 'GET') {
      const got = sql.exec('select body from rooms where id = ? and until > ?', id, now).toArray()[0];
      return got ? new Response(got.body, {headers: {...head, 'content-type': 'application/octet-stream'}}) : no(404, 'Nothing yet.');
    }
    if (request.method !== 'PUT') return no(405, 'GET or PUT.');
    if (Number(request.headers.get('content-length') ?? NOTE + 1) > NOTE) return no(413, 'Too big.');
    const body = await request.arrayBuffer();
    if (!body.byteLength || body.byteLength > NOTE) return no(413, 'Too big.');
    sql.exec('delete from rooms where until <= ?', now);
    if (sql.exec('select 1 from rooms where id = ?', id).toArray().length) return no(409, 'Taken.');
    if (sql.exec('select count(*) as n from rooms').one().n >= ROOMS) return no(507, 'Too many at once.');
    sql.exec('insert into rooms values (?, ?, ?)', id, body, now + STAY);
    return new Response(null, {status: 204, headers: head});
  }

  admit(id) {
    const q = (s, ...a) => this.ctx.storage.sql.exec(s, ...a).one().n;
    if (q('select count(*) as n from boxes where id = ?', id)) return true;
    if (q('select count(*) as n from boxes') >= BOXES) return false;
    this.ctx.storage.sql.exec('insert into boxes values (?)', id);
    return true;
  }
}
