// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the ways into a home, in words. One small table, so that the Studio and the game speak of them alike; the
// Studio only shows it, nothing here is written in a project or sent to the game.
//
//   WAYS[key] = { name, moved: is the player moved by the script, text }
//   of({ id, room, finished, atDoor, unit, seen, site })  -> { way, fallback, line, text, front }
//     id: of the property ; room: it is one rectangular room of its own (P.roomOf) ; finished: its walls have a finish (the game
//     gives the door that opens to finished rooms only) ; atDoor: the game opened it at a street
//     door ; unit: an apartment laid out inside a building ; seen: that building was measured in the game.
//     The game side is core/vcl_entry.luau ("animated") and the fade of core/vcl_remote_runtime.luau ("remote").
//     way, fallback: keys of WAYS, or null ; line: the few words of the panel ; front: VCL puts its own front door there
//
// The rule of this file: a hidden move is never called a physical continuity. Only `physical` has moved = false.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.VCLEntry = factory();
})(typeof self !== 'undefined' ? self : globalThis, function () {
  'use strict';
  const WAYS = {
    physical: { name: 'Physical', moved: false, text: 'You walk in through the door, on foot. Nothing moves you and nothing fades.' },
    hybrid: { name: 'Hybrid', moved: true, text: 'You walk into a small vestibule; while you are in it, the game moves you to the home. The move is hidden, it is still a move.' },
    animated: { name: 'Animated', moved: true, text: 'You put your hand on the handle and, behind that gesture, the game moves you to the same door in front of the home, which opens. The move is hidden, it is still a move: the room does not stand behind the street door.' },
    remote: { name: 'Remote', moved: true, text: 'A short fade, then you are in the home. The room does not stand behind the street door.' },
    // The Borough: neither of the four. The room is in the building, the wall of the corridor in front of it is not open.
    inside: { name: 'Physical room, short hidden move', moved: true, text: 'The room stands in the real building, behind the corridor. The wall of the corridor has no opening there: during the gesture at the door, the game moves you through it.' },
  };
  const ORDER = ['physical', 'hybrid', 'animated', 'remote', 'inside'];
  const NATIVE = ['capri.villa'];                   // the game's own interior, behind the game's own doors (vcl_methods: "native")
  const DOOR = { way: 'animated', fallback: 'remote' };      // a home behind a street door
  const SITE = { way: 'physical', fallback: 'remote' };      // a home that stands on open ground, behind its own door
  const falls = (k) => WAYS[k.way].name + ', falls back to ' + WAYS[k.fallback].name;
  const BARE = ' This room has no finish yet: until its walls have one, the game uses the short fade.';
  const both = (k) => WAYS[k.way].text + ' When that cannot be done: ' + WAYS[k.fallback].text.charAt(0).toLowerCase() + WAYS[k.fallback].text.slice(1);

  function of(o) {
    const h = o || {}, id = String(h.id || ''), bare = h.finished === false ? BARE : '';
    if (NATIVE.includes(id)) return { way: 'physical', fallback: null, line: WAYS.physical.name, text: WAYS.physical.text + ' It is the interior the game already has.', front: false };
    if (h.unit) return { way: 'inside', fallback: null, line: WAYS.inside.name, text: WAYS.inside.text + (h.seen ? '' : ' Nobody has seen this building in the game yet.'), front: false };
    if (h.site) return Object.assign({ line: falls(SITE), text: both(SITE) + ' The home stands on open ground, behind its own front door.' + bare, front: !!h.room }, SITE);
    if (h.atDoor || /^remote\.\d+$/.test(id)) return Object.assign({ line: falls(DOOR), text: both(DOOR) + bare, front: !!h.room }, DOOR);
    if (h.room) return Object.assign({ line: 'Not at a door yet. Then: ' + falls(DOOR), text: 'This plan belongs to no door of the game. Once built at a street door ("Buildings"): ' + both(DOOR).charAt(0).toLowerCase() + both(DOOR).slice(1) + bare, front: true }, DOOR);
    return { way: null, fallback: null, line: 'Not known here', text: 'This home is not one the Studio knows the way into, and it cannot be built at a street door as it is.', front: false };
  }
  return { WAYS, ORDER, NATIVE, of };
});
