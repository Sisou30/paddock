import SwiftUI

struct MusicScreen: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Environment(\.wide) private var wide
    @State private var vol: Double = 0
    @State private var seek: Double?

    var body: some View {
        let id = store.speaker
        let e = store.e(id)
        let st = e?.state ?? "unavailable"
        let on = !["off", "unavailable", "unknown", "standby"].contains(st)
        let playing = st == "playing"
        let spName = HomeConfig.speakers.first { $0.entity == id }?.name ?? e?.name ?? "Enceinte"
        Columns(most: 2) {
            // lecteur
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    HStack(spacing: 7) { Image(systemName: "airplayaudio").font(.system(size: 14, weight: .semibold)); Text("AirPlay · \(spName)").font(.m(14, .bold)) }
                        .foregroundStyle(on ? pal.accentText : pal.text2)
                        .padding(.horizontal, 14).frame(height: 38).background(on ? pal.on2 : pal.control, in: Capsule())
                    Spacer()
                    if let pl = store.playlist { Text(pl.title).font(.m(13, .semibold)).foregroundStyle(pal.text3).lineLimit(1) }
                }
                // rien en lecture : on présente le 1er titre de la playlist, prêt à jouer
                let first: PlaylistItem? = (!on || e?.mediaTitle == nil) ? store.playlist?.items.first : nil
                let fParts: (artist: String, title: String)? = first.map { f in
                    if let r = f.title.range(of: " - ") { return (String(f.title[..<r.lowerBound]), String(f.title[r.upperBound...])) }
                    return ("", f.title)
                }
                Artwork(url: store.imageURL(e?.string("entity_picture")) ?? first?.thumb.flatMap(URL.init(string:)), radius: 22)
                    // on an iPad on its side, the controls stay on screen
                    .frame(maxWidth: wide ? 220 : .infinity).frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 4) {
                    let launching = store.pendingTrack.map { p in !(e?.mediaTitle.map { p.title.localizedCaseInsensitiveContains($0) } ?? false) } ?? false
                    HStack(spacing: 6) {
                        if launching { ProgressView().controlSize(.small).tint(pal.accentText) } else { Image(systemName: playing ? "waveform" : first != nil ? "play.circle.fill" : "pause.circle.fill") }
                        Text(launching ? "Lancement…" : first != nil ? "Prêt · touchez ▶\u{FE0E} pour lancer" : playing ? "Lecture en cours" : on ? "En pause" : "Enceinte éteinte")
                    }.font(.m(14, .bold)).foregroundStyle(playing || launching ? pal.accentText : pal.text2)
                    Text(fParts?.title ?? e?.mediaTitle ?? (on ? "Rien en lecture" : "Enceinte éteinte"))
                        .font(.m(26, .semibold)).foregroundStyle(pal.text).lineLimit(2)
                    Text(fParts.map { [$0.artist, store.playlist?.title ?? ""].filter { !$0.isEmpty }.joined(separator: " · ") }
                         ?? [e?.string("media_artist"), e?.string("media_album_name")].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.m(16, .medium)).foregroundStyle(pal.text2).lineLimit(1)
                }
                progress(e, playing: playing)
                HStack {
                    small(e?.bool("shuffle") == true ? "shuffle.circle.fill" : "shuffle", active: e?.bool("shuffle") == true) {
                        store.call("media_player", "shuffle_set", ["entity_id": id, "shuffle": !(e?.bool("shuffle") ?? false)])
                    }
                    Spacer()
                    round("backward.end.fill") { store.media(id, "media_previous_track") }
                    Spacer()
                    Button { store.musicPlayPause() } label: {
                        Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 30, weight: .bold)).foregroundStyle(pal.onAccent)
                            .frame(width: 76, height: 76).background(pal.accent, in: Circle())
                    }.buttonStyle(PressStyle(scale: 0.9))
                    Spacer()
                    round("forward.end.fill") { store.media(id, "media_next_track") }
                    Spacer()
                    let rep = e?.string("repeat") ?? "off"
                    small(rep == "one" ? "repeat.1" : "repeat", active: rep != "off") {
                        store.call("media_player", "repeat_set", ["entity_id": id, "repeat": ["off": "all", "all": "one", "one": "off"][rep] ?? "off"])
                    }
                }
                VolumeRow(value: $vol) { store.volume(id, $0) } step: { d in vol = max(0, min(1, vol + d)); store.volume(id, vol) }
            }
            .padding(16)
            .background(pal.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))

            speakerCard(id: id, name: spName, on: on)
            queue(e)
        }
        .onAppear { vol = e?.double("volume_level") ?? 0 }
        .onChange(of: e?.double("volume_level")) { _, v in if let v { vol = v } }
        .onChange(of: store.speaker) { _, s in vol = store.e(s)?.double("volume_level") ?? 0 }
    }

    @ViewBuilder private func progress(_ e: HAEntity?, playing: Bool) -> some View {
        let dur = e?.double("media_duration") ?? 0
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let base = e?.double("media_position") ?? 0
            let at = e?.date("media_position_updated_at") ?? ctx.date
            let pos = seek ?? min(dur, base + (playing ? ctx.date.timeIntervalSince(at) : 0))
            VStack(spacing: 6) {
                GeometryReader { g in
                    let f = dur > 0 ? pos / dur : 0
                    ZStack(alignment: .leading) {
                        Capsule().fill(pal.track).frame(height: 6)
                        Capsule().fill(pal.accent).frame(width: g.size.width * CGFloat(f), height: 6)
                        Circle().fill(pal.text).frame(width: 16, height: 16).offset(x: g.size.width * CGFloat(f) - 8)
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in guard dur > 0 else { return }; seek = max(0, min(dur, Double(v.location.x / g.size.width) * dur)) }
                        .onEnded { _ in
                            if let s = seek { store.media(store.speaker, "media_seek", ["seek_position": Int(s)]) }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { seek = nil }
                        })
                }
                .frame(height: 22)
                HStack {
                    Text(Fmt.mmss(pos)); Spacer(); Text(dur > 0 ? "-" + Fmt.mmss(dur - pos) : "")
                }.font(.m(12, .semibold)).foregroundStyle(pal.text2).tnum()
            }
        }
    }

    private func speakerCard(id: String, name: String, on: Bool) -> some View {
        let sp = HomeConfig.speakers.first { $0.entity == id }
        let grouped = (sp?.members.count ?? 0) > 0
        return VStack(spacing: 12) {
            Button {
                store.media(id, on ? "turn_off" : "turn_on")
            } label: {
                HStack(spacing: 12) {
                    IconCircle(symbol: sp?.symbol ?? "hifispeaker.fill", size: 46, bg: on ? pal.accent : pal.control, fg: on ? pal.onAccent : pal.text2)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(grouped ? "HomePod mini \(name)" : name).font(.m(16, .bold)).foregroundStyle(pal.text)
                        Text((grouped ? "Paire stéréo · " : "") + (on ? "connectée" : "éteinte")).font(.m(13, .medium)).foregroundStyle(on ? pal.onSub : pal.text2)
                    }
                    Spacer()
                    PillToggle(on: on)
                }
            }.buttonStyle(PressStyle(scale: 0.98))
            HStack(spacing: 8) {
                ForEach(HomeConfig.speakers, id: \.entity) { s in
                    let cur = s.entity == id
                    let av = store.avail(s.entity)
                    Button { store.pickSpeaker(s.entity) } label: {
                        HStack(spacing: 6) {
                            // le symbole de l'appareil tient lieu de voyant : vert quand il joue
                            Image(systemName: s.symbol).font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(!av ? pal.text3 : store.e(s.entity)?.state == "playing" || (cur && on) ? pal.green : pal.text3)
                            Text(s.name).font(.m(14, .bold)).lineLimit(1).minimumScaleFactor(0.85)
                        }
                        .foregroundStyle(cur ? pal.accentText : pal.text)
                        .frame(maxWidth: .infinity).frame(height: 42)
                        .background(cur ? pal.on2 : pal.control, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .opacity(av ? 1 : 0.45)
                    }.buttonStyle(PressStyle())
                }
            }
        }
        .padding(14)
        .background(on ? pal.on : pal.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func queue(_ e: HAEntity?) -> some View {
        let title = e?.mediaTitle
        let items = store.playlist?.items ?? []
        return VStack(spacing: 4) {
            HStack {
                Text(store.playlist == nil ? "File d'attente" : "Playlist").font(.m(14, .bold)).foregroundStyle(pal.text2)
                Spacer()
                Menu {
                    ForEach(store.playlists) { p in
                        Button { store.selectPlaylist(p.title) } label: {
                            if p.title.lowercased() == store.playlistChoice.lowercased() { Label(p.title, systemImage: "checkmark") } else { Text(p.title) }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(store.playlist.map { "\($0.title) · \(Fmt.plural($0.items.count, "titre", "titres"))" } ?? "« \(store.playlistChoice) » introuvable").lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                    }
                    .font(.m(13, .bold)).foregroundStyle(pal.accentText)
                    .padding(.horizontal, 12).frame(height: 32).background(pal.control, in: Capsule())
                }
            }
            .padding(.horizontal, 6).padding(.bottom, 6)
            ForEach(items) { it in
                let cur = title != nil && it.title.localizedCaseInsensitiveContains(title ?? "§")
                let pending = !cur && store.pendingTrack?.id == it.id
                Button { store.play(from: it) } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(cur || pending ? pal.accent : pal.control)
                            if pending {
                                ProgressView().tint(pal.onAccent)
                            } else if let t = it.thumb, let u = URL(string: t), !cur {
                                AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Image(systemName: "music.note").foregroundStyle(pal.text2) }
                            } else {
                                Image(systemName: cur ? "waveform" : "music.note").font(.system(size: 16, weight: .bold)).foregroundStyle(cur ? pal.onAccent : pal.text2)
                            }
                        }
                        .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(it.title).font(.m(15, .bold)).foregroundStyle(pal.text).lineLimit(2).multilineTextAlignment(.leading)
                            if pending { Text("Lancement…").font(.m(12, .bold)).foregroundStyle(pal.accentText) }
                        }
                        Spacer()
                    }
                    .padding(8)
                    .background(cur || pending ? pal.on : .clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .animation(.easeOut(duration: 0.15), value: pending)
                }.buttonStyle(PressStyle(scale: 0.98))
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: store.pendingTrack)
        .padding(10).padding(.top, 6)
        .background(pal.sunk, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func round(_ s: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Image(systemName: s).font(.system(size: 18, weight: .bold)).foregroundStyle(pal.text)
                .frame(width: 56, height: 56).background(pal.control, in: Circle())
        }.buttonStyle(PressStyle(scale: 0.9))
    }
    private func small(_ s: String, active: Bool, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Image(systemName: s).font(.system(size: 17, weight: .semibold)).foregroundStyle(active ? pal.accentText : pal.text2)
                .frame(width: 42, height: 42).background(active ? pal.on2 : .clear, in: Circle())
        }.buttonStyle(PressStyle(scale: 0.9))
    }
}
