use std::{collections::HashMap, sync::Arc};

use tokio::sync::Mutex;
use tokio_tungstenite::tungstenite::Bytes;
use webrtc::{
    api::{
        APIBuilder, interceptor_registry::register_default_interceptors, media_engine::MediaEngine,
    },
    data_channel::RTCDataChannel,
    ice_transport::ice_candidate::{RTCIceCandidate, RTCIceCandidateInit},
    interceptor::registry::Registry,
    peer_connection::{
        RTCPeerConnection, peer_connection_state::RTCPeerConnectionState,
        sdp::session_description::RTCSessionDescription,
    },
};

use crate::log;

pub type PeerMap = Arc<Mutex<HashMap<String, Arc<Mutex<PeerSession>>>>>;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RtcRole {
    Offerer,
    Answerer,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PeerRole {
    UnauthenticatedClient,
    AuthenticatedClient,
    Node,
    TrustedHostInternal,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RemoteDescriptionState {
    Waiting,
    Set,
}

pub struct RTCConn {
    pub peer_connection: Arc<RTCPeerConnection>,
    pub data_channels: Arc<Mutex<HashMap<String, Arc<RTCDataChannel>>>>,
    pub pending_candidates: Arc<Mutex<Vec<RTCIceCandidateInit>>>,
    pub remote_desc_state: Arc<Mutex<RemoteDescriptionState>>,
    pub session_id: Arc<Mutex<Option<String>>>,
    pub role: RtcRole,
}

pub struct PeerSession {
    pub client_id: String,
    pub session_id: String,
    pub conn: Arc<Mutex<RTCConn>>,
    pub role: Arc<Mutex<PeerRole>>,
    pub ssh_bridge_stop: Arc<Mutex<Option<tokio::sync::oneshot::Sender<()>>>>,
}

impl PeerSession {
    pub fn new(
        client_id: String,
        session_id: String,
        conn: Arc<Mutex<RTCConn>>,
        role: PeerRole,
    ) -> Self {
        Self {
            client_id,
            session_id,
            conn,
            role: Arc::new(Mutex::new(role)),
            ssh_bridge_stop: Arc::new(Mutex::new(None)),
        }
    }

    pub async fn close(&self) -> Result<(), Box<dyn std::error::Error>> {
        let bridge_stop = {
            let mut stop_lock = self.ssh_bridge_stop.lock().await;
            stop_lock.take()
        };
        if let Some(tx) = bridge_stop {
            let _ = tx.send(());
            log!("Bridge stop signal sent.");
        }

        let conn = self.conn.lock().await;
        conn.close().await
    }
}

impl std::fmt::Display for RTCConn {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "(RTCPeerConnection {})", self.peer_connection)
    }
}

impl RTCConn {
    pub async fn new(role: RtcRole) -> Result<Self, Box<dyn std::error::Error>> {
        let mut m = MediaEngine::default();
        m.register_default_codecs()?;

        let mut registry = Registry::new();

        registry = register_default_interceptors(registry, &mut m)?;

        let api = APIBuilder::new()
            .with_media_engine(m)
            .with_interceptor_registry(registry)
            .build();

        let config = webrtc::peer_connection::configuration::RTCConfiguration {
            ice_servers: vec![
                // Google STUN servers (primary - most reliable)
                webrtc::ice_transport::ice_server::RTCIceServer {
                    urls: vec!["stun:stun.l.google.com:19302".to_string()],
                    ..Default::default()
                },
                webrtc::ice_transport::ice_server::RTCIceServer {
                    urls: vec!["stun:stun1.l.google.com:19302".to_string()],
                    ..Default::default()
                },
                webrtc::ice_transport::ice_server::RTCIceServer {
                    urls: vec!["stun:stun2.l.google.com:19302".to_string()],
                    ..Default::default()
                },
                webrtc::ice_transport::ice_server::RTCIceServer {
                    urls: vec!["stun:stun3.l.google.com:19302".to_string()],
                    ..Default::default()
                },
                webrtc::ice_transport::ice_server::RTCIceServer {
                    urls: vec!["stun:stun4.l.google.com:19302".to_string()],
                    ..Default::default()
                },
                // Mozilla STUN (independent provider for redundancy)
                webrtc::ice_transport::ice_server::RTCIceServer {
                    urls: vec!["stun:stun.services.mozilla.com".to_string()],
                    ..Default::default()
                },
                // Twilio STUN (enterprise-grade reliability)
                webrtc::ice_transport::ice_server::RTCIceServer {
                    urls: vec!["stun:global.stun.twilio.com:3478".to_string()],
                    ..Default::default()
                },
            ],
            // ICE configuration optimizations
            ice_candidate_pool_size: 10, // Pre-gather candidates for faster connection
            ..Default::default()
        };

        let peer_connection = Arc::new(api.new_peer_connection(config).await?);

        peer_connection.on_peer_connection_state_change(Box::new(move |s| {
            crate::log!("[HOST_RTC_DIAG] Host PeerConnection State: {}", s);
            Box::pin(async move {})
        }));

        peer_connection.on_ice_connection_state_change(Box::new(move |s| {
            crate::log!("[HOST_RTC_DIAG] Host ICE Connection State: {}", s);
            Box::pin(async move {})
        }));

        Ok(Self {
            peer_connection,
            data_channels: Arc::new(Mutex::new(HashMap::new())),
            pending_candidates: Arc::new(Mutex::new(Vec::new())),
            remote_desc_state: Arc::new(Mutex::new(RemoteDescriptionState::Waiting)),
            session_id: Arc::new(Mutex::new(None)),
            role,
        })
    }

    pub async fn add_video_track(
        &self,
        stream_id: &str,
        track_id: &str,
    ) -> Result<
        Arc<webrtc::track::track_local::track_local_static_rtp::TrackLocalStaticRTP>,
        Box<dyn std::error::Error>,
    > {
        use webrtc::rtp_transceiver::rtp_codec::RTCRtpCodecCapability;
        use webrtc::track::track_local::TrackLocal;
        use webrtc::track::track_local::track_local_static_rtp::TrackLocalStaticRTP;

        let capability = RTCRtpCodecCapability {
            mime_type: "video/VP8".to_string(),
            clock_rate: 90000,
            channels: 0,
            sdp_fmtp_line: String::new(),
            rtcp_feedback: vec![],
        };

        let video_track = Arc::new(TrackLocalStaticRTP::new(
            capability,
            track_id.to_string(),
            stream_id.to_string(),
        ));

        let _rtp_sender = self
            .peer_connection
            .add_track(Arc::clone(&video_track) as Arc<dyn TrackLocal + Send + Sync>)
            .await?;

        Ok(video_track)
    }

    pub async fn set_remote_data_channel_handler(
        &self,
        on_channel: impl Fn(Arc<RTCDataChannel>) + Send + Sync + 'static + Clone,
    ) {
        let data_channels = Arc::clone(&self.data_channels);
        self.peer_connection
            .on_data_channel(Box::new(move |d: Arc<RTCDataChannel>| {
                crate::log!(
                    "[HOST_DC_DIAG] Host received DataChannel open: label={} id={}",
                    d.label(),
                    d.id()
                );
                let d_label = d.label().to_owned();
                let d_clone = Arc::clone(&d);

                let on_channel = on_channel.clone();
                let data_channels = Arc::clone(&data_channels);

                Box::pin(async move {
                    {
                        let mut map = data_channels.lock().await;
                        map.insert(d_label.clone(), Arc::clone(&d_clone));
                    }
                    on_channel(d_clone);
                })
            }));
    }

    pub async fn create_data_channel(
        &self,
        label: &str,
    ) -> Result<Arc<RTCDataChannel>, Box<dyn std::error::Error>> {
        let dc = self
            .peer_connection
            .create_data_channel(label, None)
            .await?;
        let dc_clone = Arc::clone(&dc);
        let dc_label = label.to_string();
        let data_channels = Arc::clone(&self.data_channels);
        {
            let mut map = data_channels.lock().await;
            map.insert(dc_label, dc_clone);
        }
        Ok(dc)
    }

    pub async fn send_message(
        &self,
        label: &str,
        data: &Bytes,
    ) -> Result<(), Box<dyn std::error::Error>> {
        let map = self.data_channels.lock().await;
        if let Some(dc) = map.get(label) {
            dc.send(data).await?;
            Ok(())
        } else {
            Err(format!("Data channel '{}' not found", label).into())
        }
    }

    pub async fn add_remote_candidate(
        &self,
        candidate: String,
        sdp_mid: Option<String>,
        sdp_mline_index: Option<u16>,
    ) -> Result<(), webrtc::Error> {
        let candidate_init = RTCIceCandidateInit {
            candidate,
            sdp_mid,
            sdp_mline_index,
            ..Default::default()
        };

        let state = self.remote_desc_state.lock().await;
        match *state {
            RemoteDescriptionState::Waiting => {
                let mut pending = self.pending_candidates.lock().await;
                pending.push(candidate_init);
                Ok(())
            }
            RemoteDescriptionState::Set => {
                self.peer_connection.add_ice_candidate(candidate_init).await
            }
        }
    }

    pub async fn flush_candidates(&self) -> Result<(), webrtc::Error> {
        let mut pending = self.pending_candidates.lock().await;
        log!(
            "flush_candidates: Applying {} buffered candidates.",
            pending.len()
        );
        for candidate in pending.drain(..) {
            if let Err(e) = self.peer_connection.add_ice_candidate(candidate).await {
                log!(
                    "flush_candidates ERROR: Failed to apply remote ICE candidate: {}",
                    e
                );
            }
        }
        Ok(())
    }

    pub async fn create_answer(&self) -> Result<RTCSessionDescription, Box<dyn std::error::Error>> {
        let answer = self.peer_connection.create_answer(None).await?;
        self.peer_connection
            .set_local_description(answer.clone())
            .await?;
        Ok(answer)
    }

    pub async fn set_remote_description(
        &self,
        sdp: RTCSessionDescription,
    ) -> Result<(), Box<dyn std::error::Error>> {
        self.peer_connection.set_remote_description(sdp).await?;
        {
            let mut state = self.remote_desc_state.lock().await;
            *state = RemoteDescriptionState::Set;
        }
        self.flush_candidates().await?;
        Ok(())
    }

    pub fn on_ice_candidate<F>(&self, f: F)
    where
        F: Fn(Option<RTCIceCandidate>) + Send + Sync + 'static,
    {
        self.peer_connection.on_ice_candidate(Box::new(
            move |candidate: Option<RTCIceCandidate>| {
                f(candidate);
                Box::pin(async {})
            },
        ));
    }

    pub fn on_peer_connection_state_change<F>(&self, f: F)
    where
        F: Fn(RTCPeerConnectionState) + Send + Sync + 'static,
    {
        self.peer_connection
            .on_peer_connection_state_change(Box::new(move |state: RTCPeerConnectionState| {
                f(state);
                Box::pin(async {})
            }))
    }

    pub async fn close(&self) -> Result<(), Box<dyn std::error::Error>> {
        log!("Closing RTCConnection and all data channels");

        // Drain data channels and release the mutex BEFORE awaiting close()
        // so concurrent senders/callbacks cannot deadlock on data_channels.
        let channels: Vec<(String, Arc<RTCDataChannel>)> = {
            let mut map = self.data_channels.lock().await;
            map.drain().collect()
        };
        for (label, dc) in channels {
            log!("Closing data channel: {}", label);
            let _ = dc.close().await;
        }

        self.peer_connection.close().await?;
        Ok(())
    }
}
