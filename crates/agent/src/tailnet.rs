//! What this machine's own Tailscale client says about the tailnet: which
//! devices there are, whose they are, and so who is asking the agent.

use std::collections::HashMap;
use std::io::Read;
use std::net::IpAddr;
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

use serde::Deserialize;

const TIMEOUT: Duration = Duration::from_secs(5);

/// Whose device an address belongs to.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Owner {
    /// This machine, or another on the same account.
    Mine,
    /// A tagged device, which belongs to no account.
    Tagged,
    /// A device of someone else's.
    Other,
    /// Someone's device, seen from a tagged machine. That one belongs to no
    /// account either, so it cannot tell its owner's devices from others'.
    Unknown,
}

/// Another computer on the same account, which may run an agent.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Peer {
    pub id: String,
    pub name: String,
    pub address: IpAddr,
    /// Its full MagicDNS name, if the tailnet has one.
    pub dns: Option<String>,
    pub online: bool,
}

#[derive(Debug, Clone, Default)]
pub struct Tailnet {
    /// By name.
    pub peers: Vec<Peer>,
    owners: HashMap<IpAddr, Owner>,
    /// Whether this machine is tagged.
    tagged: bool,
}

impl Tailnet {
    pub fn read() -> Result<Self, String> {
        let executable = executable().ok_or("Tailscale is not installed")?;
        let mut child = client(executable)
            .args(["status", "--json"])
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .spawn()
            .map_err(|e| format!("could not run Tailscale: {e}"))?;
        let mut stdout = child.stdout.take().expect("stdout is piped");
        let output = std::thread::spawn(move || {
            let mut json = String::new();
            stdout.read_to_string(&mut json).map(|_| json)
        });
        let deadline = Instant::now() + TIMEOUT;
        let status = loop {
            match child.try_wait().map_err(|e| e.to_string())? {
                Some(status) => break status,
                None if Instant::now() < deadline => {
                    std::thread::sleep(Duration::from_millis(20));
                }
                None => {
                    let _ = child.kill();
                    let _ = child.wait();
                    return Err("Tailscale did not answer".into());
                }
            }
        };
        if !status.success() {
            return Err("Tailscale is not running".into());
        }
        let json = output
            .join()
            .map_err(|_| "could not read Tailscale's answer")?
            .map_err(|e| e.to_string())?;
        Self::parse(&json)
    }

    pub fn parse(json: &str) -> Result<Self, String> {
        let status: Status = serde_json::from_str(json)
            .map_err(|e| format!("could not read Tailscale's answer: {e}"))?;
        if status.backend_state != "Running" {
            return Err("Tailscale is not connected".into());
        }
        let me = status.this.ok_or("Tailscale did not name this machine")?;
        let account = me.account();
        let mut tailnet = Self {
            tagged: me.tagged(),
            ..Self::default()
        };
        for address in me.addresses() {
            tailnet.owners.insert(address, Owner::Mine);
        }
        for node in status.peer.unwrap_or_default().into_values() {
            let owner = match node.account() {
                None if node.tagged() => Owner::Tagged,
                Some(id) if account == Some(id) && node.sharee != Some(true) => Owner::Mine,
                _ => tailnet.stranger(),
            };
            let addresses = node.addresses();
            for address in &addresses {
                tailnet.owners.insert(*address, owner);
            }
            let address = addresses
                .iter()
                .find(|a| a.is_ipv4())
                .or(addresses.first())
                .copied();
            if let (Owner::Mine, true, Some(address), false) =
                (owner, node.is_computer(), address, node.id.is_empty())
            {
                tailnet.peers.push(Peer {
                    name: node.name(address),
                    dns: node.dns(),
                    id: node.id,
                    address,
                    online: node.online,
                });
            }
        }
        tailnet
            .peers
            .sort_by(|a, b| (&a.name, &a.id).cmp(&(&b.name, &b.id)));
        Ok(tailnet)
    }

    /// Whose device has `address`, or `None` for one outside the tailnet.
    pub fn owner(&self, address: IpAddr) -> Option<Owner> {
        let address = address.to_canonical();
        self.owners
            .get(&address)
            .copied()
            // A device that joined since the last look: not known to be ours.
            .or_else(|| in_tailscale_range(address).then(|| self.stranger()))
    }

    /// A device that is not known to be the owner's.
    fn stranger(&self) -> Owner {
        if self.tagged {
            Owner::Unknown
        } else {
            Owner::Other
        }
    }
}

/// The ranges Tailscale gives its devices addresses from.
pub fn in_tailscale_range(address: IpAddr) -> bool {
    match address {
        IpAddr::V4(ip) => ip.octets()[0] == 100 && (64..128).contains(&ip.octets()[1]),
        IpAddr::V6(ip) => ip.segments()[..3] == [0xfd7a, 0x115c, 0xa1e0],
    }
}

/// Whether this machine has a Tailscale client to ask. A container, such as
/// the Home Assistant add-on, has none, though its host may be on a tailnet.
pub fn is_installed() -> bool {
    executable().is_some()
}

/// The Mac app's own binary is its command line only when told so: under
/// launchd, without a shell's variables, it would try to open its window.
fn client(executable: PathBuf) -> Command {
    let mut command = Command::new(executable);
    command.env("TAILSCALE_BE_CLI", "1");
    command
}

/// A service manager's `PATH` often lacks the client, so look where the
/// installers put it too.
fn executable() -> Option<PathBuf> {
    let path = std::env::var_os("PATH").unwrap_or_default();
    std::env::split_paths(&path)
        .map(|dir| dir.join("tailscale"))
        .chain(
            [
                "/usr/bin/tailscale",
                "/usr/local/bin/tailscale",
                "/opt/homebrew/bin/tailscale",
                "/run/current-system/sw/bin/tailscale",
                "/Applications/Tailscale.app/Contents/MacOS/Tailscale",
            ]
            .map(PathBuf::from),
        )
        .find(|path| path.is_absolute() && path.is_file())
}

#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
struct Status {
    backend_state: String,
    #[serde(rename = "Self")]
    this: Option<Node>,
    peer: Option<HashMap<String, Node>>,
}

#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
struct Node {
    #[serde(default, rename = "ID")]
    id: String,
    #[serde(default)]
    host_name: String,
    #[serde(default, rename = "DNSName")]
    dns_name: String,
    #[serde(default, rename = "OS")]
    os: String,
    #[serde(default, rename = "UserID")]
    user: i64,
    #[serde(default)]
    online: bool,
    #[serde(rename = "TailscaleIPs")]
    ips: Option<Vec<IpAddr>>,
    tags: Option<Vec<String>>,
    #[serde(rename = "ShareeNode")]
    sharee: Option<bool>,
}

impl Node {
    fn tagged(&self) -> bool {
        self.tags.as_ref().is_some_and(|tags| !tags.is_empty())
    }

    /// The account the device belongs to. A tagged one belongs to none.
    fn account(&self) -> Option<i64> {
        (!self.tagged() && self.user > 0).then_some(self.user)
    }

    fn addresses(&self) -> Vec<IpAddr> {
        self.ips.clone().unwrap_or_default()
    }

    fn is_computer(&self) -> bool {
        !["ios", "android", "tvos"].contains(&self.os.to_ascii_lowercase().as_str())
    }

    fn dns(&self) -> Option<String> {
        let name = self.dns_name.trim_end_matches('.');
        (!name.is_empty()).then(|| name.to_owned())
    }

    fn name(&self, address: IpAddr) -> String {
        [
            self.dns_name.split('.').next().unwrap_or_default(),
            &self.host_name,
        ]
        .into_iter()
        .find(|name| !name.is_empty())
        .map_or_else(|| address.to_string(), str::to_owned)
    }
}

#[cfg(test)]
pub mod tests {
    use super::*;

    /// `studio` looking at its own server and phone, a tagged runner, and
    /// another person's Mac.
    pub fn sample() -> Tailnet {
        Tailnet::parse(SAMPLE).unwrap()
    }

    /// The same tailnet from `studio` with a tag of its own.
    pub fn tagged_sample() -> Tailnet {
        let tags = "\"UserID\": 1, \"Tags\": [\"tag:x\"],";
        Tailnet::parse(&SAMPLE.replacen("\"UserID\": 1,", tags, 1)).unwrap()
    }

    const SAMPLE: &str = r#"{
      "BackendState": "Running",
      "Self": { "ID": "me", "HostName": "studio", "DNSName": "studio.t.ts.net.", "OS": "macOS",
        "UserID": 1, "Online": true, "TailscaleIPs": ["100.64.0.1", "fd7a:115c:a1e0::1"] },
      "Peer": {
        "k1": { "ID": "server", "HostName": "Home", "DNSName": "home.t.ts.net.", "OS": "linux",
          "UserID": 1, "Online": true, "TailscaleIPs": ["100.64.0.2", "fd7a:115c:a1e0::2"] },
        "k2": { "ID": "phone", "HostName": "phone", "OS": "iOS", "UserID": 1, "Online": true,
          "TailscaleIPs": ["100.64.0.3"] },
        "k3": { "ID": "runner", "HostName": "runner", "OS": "linux", "UserID": 9,
          "Tags": ["tag:ci"], "Online": true, "TailscaleIPs": ["100.64.0.4"] },
        "k4": { "ID": "theirs", "HostName": "macbook", "OS": "macOS", "UserID": 2,
          "Online": true, "TailscaleIPs": ["100.64.0.5"] },
        "k5": { "ID": "attic", "HostName": "attic", "OS": "linux", "UserID": 1,
          "TailscaleIPs": ["100.64.0.6"] }
      }
    }"#;

    #[test]
    fn only_computers_on_the_same_account_are_peers() {
        let peers: Vec<_> = sample()
            .peers
            .into_iter()
            .map(|p| (p.id, p.name, p.online))
            .collect();
        assert_eq!(
            peers,
            [
                ("attic".into(), "attic".into(), false),
                ("server".into(), "home".into(), true)
            ]
        );
    }

    #[test]
    fn an_address_tells_whose_device_it_is() {
        let tailnet = sample();
        let owner = |ip: &str| tailnet.owner(ip.parse().unwrap());
        assert_eq!(owner("100.64.0.1"), Some(Owner::Mine));
        assert_eq!(owner("fd7a:115c:a1e0::2"), Some(Owner::Mine));
        assert_eq!(owner("::ffff:100.64.0.3"), Some(Owner::Mine));
        assert_eq!(owner("100.64.0.4"), Some(Owner::Tagged));
        assert_eq!(owner("100.64.0.5"), Some(Owner::Other));
        assert_eq!(owner("100.64.0.99"), Some(Owner::Other), "just joined");
        assert_eq!(owner("192.168.1.4"), None);
    }

    #[test]
    fn a_tagged_machine_cannot_tell_whose_devices_are_whose() {
        let tailnet = tagged_sample();
        let owner = |ip: &str| tailnet.owner(ip.parse().unwrap());
        assert!(tailnet.peers.is_empty());
        assert_eq!(owner("100.64.0.1"), Some(Owner::Mine));
        assert_eq!(owner("100.64.0.2"), Some(Owner::Unknown));
        assert_eq!(owner("100.64.0.4"), Some(Owner::Tagged));
        assert_eq!(owner("100.64.0.99"), Some(Owner::Unknown), "just joined");
        assert_eq!(owner("192.168.1.4"), None);
    }

    #[test]
    fn the_client_is_told_to_be_a_command_line() {
        let command = client("tailscale".into());
        let set: Vec<_> = command.get_envs().collect();
        assert_eq!(set, [("TAILSCALE_BE_CLI".as_ref(), Some("1".as_ref()))]);
    }

    #[test]
    fn a_stopped_client_is_an_error() {
        assert!(Tailnet::parse(r#"{ "BackendState": "Stopped" }"#).is_err());
        assert!(Tailnet::parse("nonsense").is_err());
    }
}
