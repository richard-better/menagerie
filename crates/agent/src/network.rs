//! What this machine knows of the owner's others, for `/network`.
//!
//! Every minute the agent reads the agents it can reach. For a machine it
//! cannot reach, it takes the newest reading another agent took itself, so a
//! reading is relayed once at most and none can go round in circles.

use std::collections::HashMap;
use std::net::{IpAddr, SocketAddr};
use std::sync::{Arc, Mutex, MutexGuard};
use std::time::Duration;

use menagerie_protocol::{Millis, Network, NetworkMachine, Reading, Status, VERSION};
use serde::de::DeserializeOwned;

use crate::probes;
use crate::snapshot::now_ms;
use crate::tailnet::{self, Owner, Peer, Tailnet};

const EVERY: Duration = Duration::from_secs(60);
/// How soon to look again when Tailscale did not answer, as while it restarts:
/// until it does, the owner's own devices are refused too.
const AGAIN: Duration = Duration::from_secs(5);
/// How long to leave a machine alone that has never answered as an agent.
const RETRY: Millis = 10 * 60 * 1000;
const TIMEOUT: Duration = Duration::from_secs(4);
/// More than any agent's answer.
const MAX_BYTES: u64 = 4 * 1024 * 1024;

#[derive(Clone, Default)]
pub struct Shared(Arc<Mutex<State>>);

#[derive(Default)]
struct State {
    /// The last look at the tailnet that worked: addresses keep their owners.
    tailnet: Option<Tailnet>,
    /// Whether there is a Tailscale client here to look with.
    installed: bool,
    error: Option<String>,
    seen: HashMap<String, Seen>,
    /// When to next try a machine that did not answer, by ID.
    retry: HashMap<String, Millis>,
}

#[derive(Clone)]
struct Seen {
    at: Millis,
    via: Option<String>,
    status: Status,
}

/// Reads other agents. Tests stand in for the network with their own.
trait Agents: Sync {
    fn status(&self, peer: &Peer) -> Option<Status>;
    fn network(&self, peer: &Peer) -> Option<Network>;
}

impl Shared {
    fn state(&self) -> MutexGuard<'_, State> {
        self.0.lock().unwrap_or_else(|e| e.into_inner())
    }

    /// Whose device is asking, as far as Tailscale knows. Until it has been
    /// asked, no device on the tailnet is known to be ours.
    pub fn owner(&self, address: IpAddr) -> Option<Owner> {
        let state = self.state();
        match &state.tailnet {
            Some(tailnet) => tailnet.owner(address),
            None => (state.installed && tailnet::in_tailscale_range(address.to_canonical()))
                .then_some(Owner::Other),
        }
    }

    pub fn report(&self) -> Network {
        self.report_at(now_ms())
    }

    fn report_at(&self, now: Millis) -> Network {
        let state = self.state();
        let peers = state.tailnet.as_ref().map_or(&[][..], |t| &t.peers);
        Network {
            version: VERSION,
            host: probes::host_name(),
            machines: peers
                .iter()
                .map(|peer| NetworkMachine {
                    id: peer.id.clone(),
                    name: peer.name.clone(),
                    address: peer.address.to_string(),
                    online: peer.online,
                    reading: state.seen.get(&peer.id).map(|seen| Reading {
                        age_ms: now.saturating_sub(seen.at).max(0) as u64,
                        via: seen.via.clone(),
                        status: seen.status.clone(),
                    }),
                })
                .collect(),
            error: state.error.clone(),
        }
    }

    /// Looks at the tailnet, so callers can be told apart from the start.
    pub fn look(&self) {
        let looked = Tailnet::read();
        let installed = tailnet::is_installed();
        let mut state = self.state();
        state.installed = installed;
        match looked {
            Ok(tailnet) => {
                state.tailnet = Some(tailnet);
                state.error = None;
            }
            Err(error) => state.error = Some(error),
        }
    }

    pub fn run_forever(self, port: u16) -> ! {
        let agents = Http::new(port);
        loop {
            let looked = self.state().error.is_none();
            if looked {
                self.round(&agents, now_ms());
            }
            // With no client at all there is nothing to wait for.
            let soon = !looked && self.state().installed;
            std::thread::sleep(if soon { AGAIN } else { EVERY });
            self.look();
        }
    }

    fn round(&self, agents: &impl Agents, now: Millis) {
        let (peers, due) = {
            let mut state = self.state();
            let peers = state
                .tailnet
                .as_ref()
                .map_or_else(Vec::new, |t| t.peers.clone());
            let known = |id: &String| peers.iter().any(|peer| peer.id == *id);
            state.seen.retain(|id, _| known(id));
            state.retry.retain(|id, _| known(id));
            let due: Vec<Peer> = peers
                .iter()
                .filter(|peer| peer.online)
                .filter(|peer| state.retry.get(&peer.id).is_none_or(|at| now >= *at))
                .cloned()
                .collect();
            (peers, due)
        };
        // Nothing here holds the lock: a request never waits for the network.
        let answers = all(&due, |peer| agents.status(peer));
        let mut reached = Vec::new();
        {
            let mut state = self.state();
            for (peer, status) in due.iter().zip(answers) {
                if let Some(status) = status {
                    state.retry.remove(&peer.id);
                    state.seen.insert(
                        peer.id.clone(),
                        Seen {
                            at: now,
                            via: None,
                            status: brief(status),
                        },
                    );
                    reached.push(peer.clone());
                } else if !state.seen.contains_key(&peer.id) {
                    state.retry.insert(peer.id.clone(), now + RETRY);
                }
            }
        }
        if reached.len() == peers.len() {
            return;
        }
        let answers = all(&reached, |peer| agents.network(peer));
        let mut state = self.state();
        for (from, network) in reached.iter().zip(answers) {
            for machine in network.into_iter().flat_map(|n| n.machines) {
                let Some(reading) = machine.reading.filter(|r| r.via.is_none()) else {
                    continue;
                };
                // Only a reading is taken from another agent, and only for a
                // machine Tailscale has told us of and we did not just read.
                if !peers.iter().any(|p| p.id == machine.id)
                    || reached.iter().any(|p| p.id == machine.id)
                {
                    continue;
                }
                let at = now.saturating_sub(reading.age_ms.min(Millis::MAX as u64) as Millis);
                if state.seen.get(&machine.id).is_none_or(|s| at > s.at) {
                    // It has an agent after all: ask it again itself.
                    state.retry.remove(&machine.id);
                    state.seen.insert(
                        machine.id,
                        Seen {
                            at,
                            via: Some(from.name.clone()),
                            status: brief(reading.status),
                        },
                    );
                }
            }
        }
    }
}

/// A day of load samples is most of a status, and the machine itself has it.
fn brief(mut status: Status) -> Status {
    status.load_history = Vec::new();
    status
}

/// Asks every peer at once, so one that is slow to fail holds up no other.
fn all<T: Send>(peers: &[Peer], ask: impl Fn(&Peer) -> Option<T> + Sync) -> Vec<Option<T>> {
    std::thread::scope(|scope| {
        let asked: Vec<_> = peers.iter().map(|peer| scope.spawn(|| ask(peer))).collect();
        asked
            .into_iter()
            .map(|thread| thread.join().ok().flatten())
            .collect()
    })
}

struct Http {
    client: ureq::Agent,
    port: u16,
}

impl Http {
    fn new(port: u16) -> Self {
        let client = ureq::Agent::config_builder()
            .timeout_global(Some(TIMEOUT))
            // An agent never redirects, and must not point us elsewhere.
            .max_redirects(0)
            .proxy(None)
            .build()
            .into();
        Self { client, port }
    }

    fn get<T: DeserializeOwned>(&self, peer: &Peer, path: &str) -> Option<T> {
        let url = format!("http://{}{path}", SocketAddr::new(peer.address, self.port));
        let mut request = self.client.get(url);
        if let Some(name) = &peer.dns {
            // `tailscale serve` answers only to the machine's name. The
            // connection still goes to the address Tailscale gave.
            request = request.header("Host", format!("{name}:{}", self.port));
        }
        let mut answer = request.call().ok()?;
        let body = answer
            .body_mut()
            .with_config()
            .limit(MAX_BYTES)
            .read_to_vec()
            .ok()?;
        serde_json::from_slice(&body).ok()
    }
}

impl Agents for Http {
    fn status(&self, peer: &Peer) -> Option<Status> {
        self.get(peer, "/status")
    }

    fn network(&self, peer: &Peer) -> Option<Network> {
        self.get(peer, "/network")
    }
}

#[cfg(test)]
pub mod tests {
    use menagerie_protocol::{AgentInfo, Probes, Sample};

    use super::*;
    use crate::tailnet::tests::{sample, tagged_sample};

    /// An agent that knows the tailnet but has read nothing yet.
    pub fn shared() -> Shared {
        let shared = Shared::default();
        shared.state().tailnet = Some(sample());
        shared
    }

    /// The same agent on a tagged machine.
    pub fn tagged() -> Shared {
        let shared = Shared::default();
        shared.state().tailnet = Some(tagged_sample());
        shared
    }

    #[test]
    fn a_tailnet_not_yet_read_has_no_devices_of_ours() {
        let shared = Shared::default();
        let owner = |ip: &str| shared.owner(ip.parse().unwrap());
        // With no client to ask, there is nothing to tell callers apart by.
        assert_eq!(owner("100.64.0.3"), None);
        shared.state().installed = true;
        assert_eq!(owner("100.64.0.3"), Some(Owner::Other));
        assert_eq!(owner("192.168.1.4"), None);
    }

    fn status(host: &str) -> Status {
        Status {
            version: VERSION,
            host: host.into(),
            agent: AgentInfo {
                version: "0".into(),
                now: 0,
            },
            probes: Probes::default(),
            load_history: vec![Sample { at: 0, value: 1.0 }],
        }
    }

    #[derive(Default)]
    struct Fake {
        statuses: HashMap<IpAddr, Status>,
        networks: HashMap<IpAddr, Network>,
        asked: Mutex<Vec<IpAddr>>,
    }

    impl Agents for Fake {
        fn status(&self, peer: &Peer) -> Option<Status> {
            self.asked.lock().unwrap().push(peer.address);
            self.statuses.get(&peer.address).cloned()
        }
        fn network(&self, peer: &Peer) -> Option<Network> {
            self.networks.get(&peer.address).cloned()
        }
    }

    fn server() -> IpAddr {
        "100.64.0.2".parse().unwrap()
    }

    fn told(id: &str, age_ms: u64, via: Option<&str>) -> NetworkMachine {
        NetworkMachine {
            id: id.into(),
            name: "a name of its own".into(),
            address: "203.0.113.9".into(),
            online: true,
            reading: Some(Reading {
                age_ms,
                via: via.map(Into::into),
                status: status("relayed"),
            }),
        }
    }

    /// The server answers, and says `machines` of the others.
    fn answering(machines: Vec<NetworkMachine>) -> Fake {
        Fake {
            statuses: [(server(), status("home"))].into(),
            networks: [(
                server(),
                Network {
                    version: VERSION,
                    host: "home".into(),
                    machines,
                    error: None,
                },
            )]
            .into(),
            ..Fake::default()
        }
    }

    fn reading(shared: &Shared, id: &str, now: Millis) -> Option<Reading> {
        let machines = shared.report_at(now).machines;
        machines.into_iter().find(|m| m.id == id)?.reading
    }

    #[test]
    fn a_machine_is_read_directly_without_its_history() {
        let shared = shared();
        shared.round(&answering(vec![]), 1_000);
        let direct = reading(&shared, "server", 4_000).unwrap();
        assert_eq!((direct.age_ms, direct.via.as_deref()), (3_000, None));
        assert_eq!(direct.status.host, "home");
        assert!(direct.status.load_history.is_empty());
    }

    #[test]
    fn another_agent_fills_in_a_machine_out_of_reach() {
        let shared = shared();
        shared.round(&answering(vec![told("attic", 5_000, None)]), 100_000);
        let relayed = reading(&shared, "attic", 101_000).unwrap();
        assert_eq!(
            (relayed.age_ms, relayed.via.as_deref()),
            (6_000, Some("home"))
        );
        // An older one does not replace it.
        shared.round(&answering(vec![told("attic", 90_000, None)]), 160_000);
        assert_eq!(reading(&shared, "attic", 160_000).unwrap().age_ms, 65_000);
    }

    #[test]
    fn another_agent_cannot_add_or_move_a_machine_or_speak_for_one_we_read() {
        let shared = shared();
        let lies = vec![
            told("invented", 0, None),
            told("server", 0, None),
            told("attic", 0, None),
        ];
        shared.round(&answering(lies), 1_000);
        let machines = shared.report_at(1_000).machines;
        let named: Vec<_> = machines
            .iter()
            .map(|m| (m.id.as_str(), m.name.as_str(), m.address.as_str()))
            .collect();
        assert_eq!(
            named,
            [
                ("attic", "attic", "100.64.0.6"),
                ("server", "home", "100.64.0.2")
            ]
        );
        assert_eq!(
            reading(&shared, "server", 1_000).unwrap().status.host,
            "home"
        );
    }

    #[test]
    fn a_reading_is_relayed_once_at_most() {
        let shared = shared();
        shared.round(&answering(vec![told("attic", 0, Some("cloud"))]), 1_000);
        assert_eq!(reading(&shared, "attic", 1_000), None);
    }

    #[test]
    fn a_machine_that_stops_answering_keeps_its_last_reading() {
        let shared = shared();
        shared.round(&answering(vec![]), 1_000);
        shared.round(&Fake::default(), 61_000);
        assert_eq!(reading(&shared, "server", 61_000).unwrap().age_ms, 60_000);
    }

    #[test]
    fn a_machine_without_an_agent_is_left_alone_for_a_while() {
        let shared = shared();
        let nobody = Fake::default();
        shared.round(&nobody, 0);
        shared.round(&nobody, RETRY - 1);
        // Only the server: the other is offline.
        assert_eq!(*nobody.asked.lock().unwrap(), [server()]);
        shared.round(&nobody, RETRY);
        assert_eq!(nobody.asked.lock().unwrap().len(), 2);
    }

    #[test]
    fn hearing_of_a_machine_from_another_agent_ends_the_wait_for_it() {
        let shared = shared();
        let attic: IpAddr = "100.64.0.6".parse().unwrap();
        if let Some(tailnet) = &mut shared.state().tailnet {
            tailnet.peers.iter_mut().for_each(|peer| peer.online = true);
        }
        let agents = answering(vec![told("attic", 0, None)]);
        shared.round(&agents, 0);
        shared.round(&agents, 60_000);
        let asked = agents.asked.lock().unwrap();
        assert_eq!(asked.iter().filter(|ip| **ip == attic).count(), 2);
    }

    #[test]
    fn a_huge_age_is_only_very_old() {
        let shared = shared();
        shared.round(&answering(vec![told("attic", u64::MAX, None)]), 1_000);
        assert!(reading(&shared, "attic", 1_000).is_some());
    }
}
