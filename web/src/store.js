// SPDX-License-Identifier: GPL-3.0-or-later
// Designs live in IndexedDB on this device and go nowhere else.
let db;
const wrap = q => new Promise((ok, no) => { q.onsuccess = () => ok(q.result); q.onerror = () => no(q.error); });
export async function openStore() {
  const q = indexedDB.open('heliosflow', 1); q.onupgradeneeded = () => q.result.createObjectStore('designs', { keyPath: 'id' }); db = await wrap(q);
}
const store = mode => { if (!db) throw new Error('No storage'); return db.transaction('designs', mode).objectStore('designs'); };
export const all = async () => (await wrap(store('readonly').getAll())).sort((a, b) => b.updated - a.updated);
export const put = row => wrap(store('readwrite').put(row));
export const remove = id => wrap(store('readwrite').delete(id));
