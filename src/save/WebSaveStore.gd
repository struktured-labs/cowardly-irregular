class_name WebSaveStore
extends RefCounted

## Puts one save file into the browser's storage at once, and says when the browser has it.
##
## The engine keeps user:// in memory and copies ALL of it to IndexedDB some 26-30 frames after a file closes, so a tab closed
## right after "Game saved" lost the save (measured 2026-12-24, .932 and .933; it stopped the .933 web publish).
## This writes the same row the engine would write, in one transaction of its own. The engine's copy still runs and later replaces it.

## Seconds without an answer before the player is told to keep the tab open.
const ANSWER_SEC := 15.0
const NO_ANSWER := "no answer"

## window.cowirSaves. An engine copy already running cannot remove a new row: it lists memory and opens its read of the store in one task,
## and the browser runs our write after that read, so the copy never sees a row its own list lacks. Our write waits for it instead.
const JS := """
(function () {
  if (window.cowirSaves) return;
  var NAME = '/userfs', STORE = 'FILE_DATA', FILE = 33206, DIR = 16895;
  var db = null, latest = {};
  function open(ok, fail) {
    if (db) return ok(db);
    var rq;
    try { rq = window.indexedDB.open(NAME); } catch (e) { return fail(e.name || String(e)); }
    rq.onupgradeneeded = function () { rq.transaction.abort(); };
    rq.onerror = function (e) { e.preventDefault(); fail(rq.error ? rq.error.name : 'no storage'); };
    rq.onsuccess = function () {
      db = rq.result;
      db.onclose = function () { db = null; };
      db.onversionchange = function () { db.close(); db = null; };
      ok(db);
    };
  }
  // One retry on a fresh connection: a browser can drop ours without telling (a phone's tab coming back from the background).
  function put(d, path, row, ok, fail, retried) {
    if (latest[path] !== row) return ok();  // a newer save or a delete took over while this one waited or was retried
    function lost(why) {
      if (retried || why === 'QuotaExceededError') return fail(why);
      try { d.close(); } catch (e) {}
      if (db === d) db = null;
      open(function (d2) { put(d2, path, row, ok, fail, true); }, fail);
    }
    var tx = null;
    try {
      tx = d.transaction(STORE, 'readwrite');
      var st = tx.objectStore(STORE), parts = path.split('/');
      tx.oncomplete = ok;
      tx.onabort = function () { lost(tx.error ? tx.error.name : 'aborted'); };
      for (var i = 3; i < parts.length; i++) st.put({ timestamp: row.timestamp, mode: DIR }, parts.slice(0, i).join('/'));
      st.put(row, path);
      if (tx.commit) tx.commit();
    } catch (e) {
      // Without this the folder rows would commit alone and answer 'stored' for a file that is not there.
      if (tx) { tx.oncomplete = tx.onabort = null; try { tx.abort(); } catch (e2) {} }
      lost(e.name || String(e));
    }
  }
  // Asks the browser once not to throw our saves away when the device runs low on space. Not in Firefox: there it opens
  // a permission question in the middle of play, and a no would be remembered.
  var asked = false;
  function askToKeep() {
    if (asked) return;
    asked = true;
    var st = window.navigator && window.navigator.storage;
    if (!st || !st.persist || !st.persisted || 'mozInnerScreenX' in window) return;
    st.persisted().then(function (kept) { return kept || st.persist(); })
      .then(function (kept) { console.log('[SAVE] the browser will ' + (kept ? 'keep' : 'not promise to keep') + ' saves when space runs low'); })
      .catch(function () {});
  }
  window.cowirSaves = {
    done: null,
    warm: function () { open(function () {}, function () {}); },
    store: function (id, path, text) {
      var self = this, said = false;
      function say(ok, why) { if (!said) { said = true; if (self.done) self.done(id, ok, why || ''); } }
      var u = new TextEncoder().encode(text);
      var row = { timestamp: new Date(), mode: FILE, contents: new Int8Array(u.buffer, u.byteOffset, u.byteLength) };
      latest[path] = row;
      open(function (d) {
        put(d, path, row, function () { say(true); askToKeep(); }, function (why) { say(false, why); });
      }, function (why) { say(false, why); });
    },
    forget: function (path) {
      delete latest[path];
      open(function (d) { try { d.transaction(STORE, 'readwrite').objectStore(STORE).delete(path); } catch (e) { db = null; } }, function () {});
    }
  };
})();
"""

## The running game's store, for the writers of settings, rules and controls; null on a real disk.
static var current: WebSaveStore = null

var _js = null  ## window.cowirSaves; a test puts a stand-in here
var _callback = null  ## held: the page's only reference to it does not keep it alive
var _waiting: Dictionary = {}  ## {id: Callable(ok: bool, why: String)}
var _overdue: Dictionary = {}  ## those already told "no answer": a late yes is still passed on, or they would save for ever
var _next_id: int = 0


## The store for this build, or null where the file system is a real one.
static func create() -> WebSaveStore:
	if not OS.has_feature("web"):
		return null
	JavaScriptBridge.eval(JS, true)
	var page = JavaScriptBridge.get_interface("cowirSaves")
	if page == null:
		push_warning("[SAVE] the browser's storage could not be reached; the engine's own copy is the only one")
		return null
	var s := WebSaveStore.new()
	s._js = page
	s._callback = JavaScriptBridge.create_callback(s._on_answer)
	page.done = s._callback
	page.warm()
	return s


## Stores `text` as the file at `user_path`; `done` gets (true, "") when the browser has it, or (false, why). Only "no answer" can be followed by a late (true, "").
func store(user_path: String, text: String, done: Callable) -> int:
	_next_id += 1
	var id := _next_id
	if _waiting.size() >= 100:  # a browser that never answers must not grow this for ever
		_waiting.erase(_waiting.keys()[0])
	_waiting[id] = done
	_js.store(id, ProjectSettings.globalize_path(user_path), text)
	return id


## Hands a file just written under user:// to the browser as well, so closing the tab right after a change does not undo it.
## Quiet: the player is told about a refused SAVE; this one only leaves a line in the log, naming the file and never its contents.
static func keep(user_path: String) -> void:
	if current == null:
		return
	current.store(user_path, FileAccess.get_file_as_string(user_path), func(ok: bool, why: String) -> void:
		if not ok:
			push_warning("[SAVE] the browser did not store %s: %s" % [user_path.get_file(), why]))


## A file just deleted under user:// leaves the browser too: the engine copies on a write, not on a removal, so it would be back on the next visit.
static func gone(user_path: String) -> void:
	if current != null:
		current.forget(user_path)


## A deleted save leaves the browser too, instead of coming back on the next visit.
func forget(user_path: String) -> void:
	_js.forget(ProjectSettings.globalize_path(user_path))


## No answer in time: the save may still land, but the player must not be told it has.
func expire(id: int) -> void:
	if not _waiting.has(id):
		return
	var done: Callable = _waiting[id]
	_waiting.erase(id)
	_overdue[id] = done
	done.call(false, NO_ANSWER)


func _on_answer(args: Array) -> void:
	if args.size() < 3:
		return
	_finish(int(args[0]), bool(args[1]), str(args[2]))


func _finish(id: int, ok: bool, why: String) -> void:
	var late := _overdue.has(id)
	var from: Dictionary = _overdue if late else _waiting
	if not from.has(id):
		return
	var done: Callable = from[id]
	from.erase(id)
	if ok or not late:
		done.call(ok, why)


## What the player reads when the browser did not store the save.
static func refusal_text(why: String) -> String:
	if why == NO_ANSWER:
		return "The browser has not confirmed your save yet — keep this tab open and save again"
	if why == "QuotaExceededError":
		return "The browser's storage is full, so your save may be lost when you close the tab"
	return "This browser is not keeping your save — it may be lost when you close the tab"
