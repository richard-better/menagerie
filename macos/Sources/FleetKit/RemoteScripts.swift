import Foundation

/// A rebuild running on another machine in a session of its own, so it outlives
/// the connection that started it and the app. Its log and exit status are
/// files on that machine, under `$XDG_STATE_HOME/menagerie/jobs/<id>`.
public struct RemoteJob: Sendable, Equatable, Codable {
  public var id: String
  public var ssh: String
  public init(ssh: String, id: String = UUID().uuidString.lowercased()) {
    self.ssh = ssh
    self.id = id
  }
  /// The id goes into shell scripts, so it is a UUID and nothing else.
  public var isValid: Bool { id.wholeMatch(of: /[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/) != nil }
}

/// The scripts that start, follow and cancel a `RemoteJob` on its machine. The
/// Mac runs them through `ssh`, the iPhone through its own SSH client.
public enum RemoteScripts {
  // These scripts pass through the machine's login shell, which may be fish,
  // inside single quotes: they hold no backslashes, which fish reads there.
  private static let directory = #"${XDG_STATE_HOME:-$HOME/.local/state}/menagerie/jobs"#
  /// Whether the process group `$1` still has a member, whoever owns it.
  private static let alive = #"alive() { ps -A -o pgid= | grep -qx " *$1"; }"#
  /// Writes the rebuild's log: each line after a header with the time it was
  /// written, as `StampedLines` reads it, which `srand` gives in any POSIX
  /// awk. Nix's progress results are left out: they are most of its
  /// `internal-json` log, and neither the log nor the trace shows them.
  static let stampProgram =
    #"BEGIN { print "menagerie-timed 1"; fflush() } "#
    + #"/^@nix [{]"action":"result"/ && !/"type":104[}]$/ { next } "#
    + #"{ srand(); t = srand(); print t, $0; fflush() }"#
  /// Saves the script on stdin and runs it in a session of its own. One
  /// rebuild runs at a time: another already running is named and left alone.
  public static func start(_ id: String) -> String {
    #"""
    umask 077
    base=\#(directory)
    dir=$base/\#(id)
    \#(alive)
    mkdir -p "$base" || exit 1
    for other in "$base"/*; do
      [ -s "$other/pid" ] && [ ! -e "$other/status" ] || continue
      if alive "$(cat "$other/pid")"; then
        echo "menagerie-running ${other##*/}"
        exit 4
      fi
    done
    find "$base" -mindepth 1 -maxdepth 1 -type d -mtime +7 -exec rm -rf {} + 2>/dev/null
    mkdir "$dir" || exit 1
    command -v awk >/dev/null 2>&1 || { echo 'This machine has no awk to log the rebuild with.'; exit 1; }
    cat >"$dir/run" || exit 1
    stamp=\#(shellQuote(stampProgram))
    # mawk reads a pipe a buffer at a time unless asked not to, which would
    # hold the log back until the rebuild ends.
    awk=awk
    case $(awk -W version 2>&1 </dev/null) in mawk*) awk='awk -W interactive' ;; esac
    job='trap : TERM HUP INT; : >"$1/log"; echo $$ >"$1/pid"; { trap : TERM HUP INT; env -u __ETC_PROFILE_NIX_SOURCED sh -l "$1/run" 2>&1; echo $? >"$1/status.tmp"; } | $3 "$2" >"$1/log"; mv "$1/status.tmp" "$1/status"'
    if command -v setsid >/dev/null 2>&1; then
      setsid sh -c "$job" menagerie "$dir" "$stamp" "$awk" </dev/null >/dev/null 2>&1 &
    elif command -v perl >/dev/null 2>&1; then
      perl -MPOSIX -e 'setsid(); exec @ARGV' sh -c "$job" menagerie "$dir" "$stamp" "$awk" </dev/null >/dev/null 2>&1 &
    else
      echo 'This machine has neither setsid nor perl to run the rebuild on its own.'
      exit 1
    fi
    n=0
    while [ ! -s "$dir/pid" ] && [ "$n" -lt 50 ]; do
      sleep 0.1
      n=$((n + 1))
    done
    [ -s "$dir/pid" ] || { echo 'The rebuild did not start.'; exit 1; }
    """#
  }
  /// The id of the rebuild a start found already running, from what the start
  /// script printed when it exited 4.
  public static func running(in output: String) -> String? {
    output.firstMatch(of: /(?m)^menagerie-running (\S+)$/).map { String($0.1) }
  }
  /// Prints the log from byte `offset` as it grows, then one line saying how
  /// the job ended: its exit status, `lost` if it died without one, or `gone`
  /// if the machine no longer knows it.
  public static func follow(_ id: String, offset: Int) -> String {
    #"""
    dir=\#(directory)/\#(id)
    \#(alive)
    [ -e "$dir/log" ] || { echo 'menagerie-job \#(id) gone'; exit 0; }
    off=\#(offset)
    drain() {
      size=$(($(wc -c <"$dir/log")))
      if [ "$size" -gt "$off" ]; then
        tail -c "+$((off + 1))" "$dir/log" | head -c "$((size - off))"
        off=$size
      fi
    }
    while :; do
      if [ -e "$dir/status" ]; then
        drain
        echo "menagerie-job \#(id) exit $(cat "$dir/status")"
        exit 0
      fi
      if ! alive "$(cat "$dir/pid" 2>/dev/null)"; then
        sleep 1
        [ -e "$dir/status" ] && continue
        drain
        echo 'menagerie-job \#(id) lost'
        exit 0
      fi
      drain
      sleep 1
    done
    """#
  }
  /// Ends the job's whole process group, as the user and then through sudo for
  /// what runs as root. Exits 3 if something in it is beyond both.
  public static func cancel(_ id: String) -> String {
    #"""
    dir=\#(directory)/\#(id)
    \#(alive)
    pid=$(cat "$dir/pid" 2>/dev/null)
    [ -n "$pid" ] || exit 0
    stop() {
      kill -s "$1" -- "-$pid" 2>/dev/null
      sudo -n kill -s "$1" -- "-$pid" 2>/dev/null
    }
    gone() {
      n=0
      while alive "$pid"; do
        [ "$n" -lt "$1" ] || return 1
        sleep 0.2
        n=$((n + 1))
      done
    }
    stop TERM
    gone 25 && exit 0
    stop KILL
    gone 10 && exit 0
    exit 3
    """#
  }
}

/// Splits what a follower prints into the log's bytes and the line that ends it.
public struct JobStream: Sendable {
  public enum Ending: Equatable, Sendable {
    case exit(Int32)
    case lost, gone
  }
  private let marker: [UInt8]
  private var held: [UInt8] = []
  public private(set) var ending: Ending?
  /// How many bytes of the log have been passed on, to resume from.
  public private(set) var offset = 0
  public init(id: String) { marker = Array("menagerie-job \(id) ".utf8) }
  /// Returns the log bytes in `data`, holding back what may be the last line.
  public mutating func feed(_ data: Data) -> Data {
    guard ending == nil else { return Data() }
    held.append(contentsOf: data)
    var keep = held.count
    if let start = held.firstRange(of: marker)?.lowerBound {
      keep = start
      let rest = held[(start + marker.count)...]
      if let end = rest.firstIndex(of: 10) {
        let word = String(decoding: rest[..<end], as: UTF8.self)
        if word.hasPrefix("exit "), let status = Int32(word.dropFirst(5)) {
          ending = .exit(status)
        } else {
          ending = word == "gone" ? .gone : .lost
        }
      }
    } else {
      // The marker may have begun at the end of this chunk.
      for length in stride(from: min(marker.count - 1, held.count), to: 0, by: -1)
      where held.suffix(length).elementsEqual(marker.prefix(length)) {
        keep = held.count - length
        break
      }
    }
    let log = Data(held[..<keep])
    held.removeFirst(keep)
    if ending != nil { held = [] }
    offset += log.count
    return log
  }
}

/// Decodes UTF-8 that arrives in chunks, keeping a character split across two
/// whole.
public struct UTF8Chunks: Sendable {
  public init() {}
  private var tail = Data()
  public mutating func decode(_ data: Data) -> String {
    var bytes = tail + data
    tail = Data()
    // An unfinished character is at most three bytes: a lead with too few
    // continuation bytes after it.
    for back in 1...3 where back <= bytes.count {
      let byte = bytes[bytes.count - back]
      if byte & 0xc0 == 0x80 { continue }
      let length = byte >= 0xf0 ? 4 : byte >= 0xe0 ? 3 : byte >= 0xc0 ? 2 : 1
      if length > back {
        tail = bytes.suffix(back)
        bytes.removeLast(back)
      }
      break
    }
    return String(decoding: bytes, as: UTF8.self)
  }
}
