# Client engine fixtures

`innertube/*.json` are real anonymous YouTube Music (InnerTube `WEB_REMIX`)
responses captured on 2026-10-16 by BitChord's
`web/scripts/capture-fixtures.mjs`
(https://github.com/kushagrasinghx/BitChord, GPL-3.0, same licence as NOVA
Player). They were copied from BitChord's `web/fixtures/innertube/` and
minified (whitespace only; content unchanged). Probe track: Radiohead,
"Let Down".

| File | Request |
|---|---|
| `search-all.json` | `search`, no filter |
| `search-songs.json`, `search-albums.json` | `search` with the Songs / Albums params |
| `search-suggestions.json` | `music/get_search_suggestions`, input `radioh` |
| `browse-home.json`, `browse-moods-and-genres.json` | `browse` `FEmusic_home` / `FEmusic_moods_and_genres` |
| `browse-album.json`, `browse-playlist.json`, `browse-artist.json` | `browse` with an `MPREb_…` / `VL…` / `UC…` id |
| `next-radio.json` | `next` with `playlistId: RDAMVM<videoId>`, `isAudioOnly` |

There are no Spotify Web API captures; the Spotify parser tests use small
hand-written JSON that follows Spotify's documented response shapes.
