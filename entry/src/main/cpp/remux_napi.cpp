#include <napi/native_api.h>
#include <multimedia/player_framework/native_avsource.h>
#include <multimedia/player_framework/native_avdemuxer.h>
#include <multimedia/player_framework/native_avmuxer.h>
#include <multimedia/player_framework/native_avformat.h>
#include <multimedia/player_framework/native_avmemory.h>
#include <multimedia/player_framework/native_avcodec_base.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <string>

namespace {

struct TrackReader {
  int fd = -1;
  OH_AVSource* source = nullptr;
  OH_AVDemuxer* demuxer = nullptr;
  OH_AVFormat* sourceFormat = nullptr;
  OH_AVFormat* trackFormat = nullptr;
  OH_AVMemory* mem = nullptr;
  uint32_t inTrack = 0;
  int32_t outTrack = -1;
  OH_AVCodecBufferAttr attr{};
  bool has = false;
  bool eos = false;
  int err = 0;

  ~TrackReader() {
    if (mem) OH_AVMemory_Destroy(mem);
    if (trackFormat) OH_AVFormat_Destroy(trackFormat);
    if (sourceFormat) OH_AVFormat_Destroy(sourceFormat);
    if (demuxer) OH_AVDemuxer_Destroy(demuxer);
    if (source) OH_AVSource_Destroy(source);
    if (fd >= 0) close(fd);
  }

  bool Open(const std::string& path, int32_t wantType) {
    fd = open(path.c_str(), O_RDONLY);
    if (fd < 0) { err = 1001; return false; }
    struct stat st{};
    if (fstat(fd, &st) != 0 || st.st_size <= 0) { err = 1002; return false; }
    source = OH_AVSource_CreateWithFD(fd, 0, st.st_size);
    if (!source) { err = 1003; return false; }
    demuxer = OH_AVDemuxer_CreateWithSource(source);
    if (!demuxer) { err = 1004; return false; }
    sourceFormat = OH_AVSource_GetSourceFormat(source);
    if (!sourceFormat) { err = 1005; return false; }
    int32_t count = 0;
    if (!OH_AVFormat_GetIntValue(sourceFormat, OH_MD_KEY_TRACK_COUNT, &count)) { err = 1006; return false; }
    for (int32_t i = 0; i < count; ++i) {
      OH_AVFormat* tf = OH_AVSource_GetTrackFormat(source, i);
      if (!tf) continue;
      int32_t type = -1;
      bool ok = OH_AVFormat_GetIntValue(tf, OH_MD_KEY_TRACK_TYPE, &type);
      if (ok && type == wantType) {
        inTrack = static_cast<uint32_t>(i);
        trackFormat = tf;
        break;
      }
      OH_AVFormat_Destroy(tf);
    }
    if (!trackFormat) { err = 1007; return false; }
    if (OH_AVDemuxer_SelectTrackByID(demuxer, inTrack) != AV_ERR_OK) { err = 1008; return false; }
    mem = OH_AVMemory_Create(32 * 1024 * 1024);
    if (!mem) { err = 1009; return false; }
    return true;
  }

  bool Advance() {
    if (eos) { has = false; return true; }
    while (true) {
      OH_AVCodecBufferAttr a{};
      OH_AVErrCode r = OH_AVDemuxer_ReadSample(demuxer, inTrack, mem, &a);
      if (r != AV_ERR_OK) { err = 2000 + static_cast<int>(r); eos = true; has = false; return false; }
      if (a.flags & AVCODEC_BUFFER_FLAGS_EOS) { eos = true; has = false; return true; }
      if (a.size <= 0) continue;
      attr = a;
      has = true;
      return true;
    }
  }
};

std::string Str(napi_env env, napi_value v) {
  size_t n = 0;
  napi_get_value_string_utf8(env, v, nullptr, 0, &n);
  std::string s(n + 1, '\0');
  napi_get_value_string_utf8(env, v, s.data(), n + 1, &n);
  s.resize(n);
  return s;
}

} // namespace

// remux(videoPath, audioPath, outPath): stream-copy first video + audio tracks into one MP4.
napi_value Remux(napi_env env, napi_callback_info info) {
  size_t argc = 3;
  napi_value argv[3] = {nullptr, nullptr, nullptr};
  napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
  auto reply = [&](const std::string& s) {
    napi_value out = nullptr;
    napi_create_string_utf8(env, s.c_str(), s.size(), &out);
    return out;
  };
  if (argc < 3) return reply("ERR:missing args");
  std::string videoPath = Str(env, argv[0]);
  std::string audioPath = Str(env, argv[1]);
  std::string outPath = Str(env, argv[2]);
  TrackReader video, audio;
  if (!video.Open(videoPath, MEDIA_TYPE_VID)) return reply("ERR:video_open_" + std::to_string(video.err));
  if (!audioPath.empty()) {
    if (!audio.Open(audioPath, MEDIA_TYPE_AUD)) return reply("ERR:audio_open_" + std::to_string(audio.err));
  }
  int outFd = open(outPath.c_str(), O_CREAT | O_RDWR | O_TRUNC, 0600);
  if (outFd < 0) return reply("ERR:out_open");
  OH_AVMuxer* muxer = OH_AVMuxer_Create(outFd, AV_OUTPUT_FORMAT_MPEG_4);
  if (!muxer) { close(outFd); unlink(outPath.c_str()); return reply("ERR:muxer_create"); }
  int32_t vOut = -1, aOut = -1;
  OH_AVErrCode r = OH_AVMuxer_AddTrack(muxer, &vOut, video.trackFormat);
  if (r != AV_ERR_OK) { OH_AVMuxer_Destroy(muxer); close(outFd); unlink(outPath.c_str()); return reply("ERR:add_video_" + std::to_string(r)); }
  video.outTrack = vOut;
  if (!audioPath.empty()) {
    r = OH_AVMuxer_AddTrack(muxer, &aOut, audio.trackFormat);
    if (r != AV_ERR_OK) { OH_AVMuxer_Destroy(muxer); close(outFd); unlink(outPath.c_str()); return reply("ERR:add_audio_" + std::to_string(r)); }
    audio.outTrack = aOut;
  }
  r = OH_AVMuxer_Start(muxer);
  if (r != AV_ERR_OK) { OH_AVMuxer_Destroy(muxer); close(outFd); unlink(outPath.c_str()); return reply("ERR:muxer_start_" + std::to_string(r)); }

  bool ok = video.Advance();
  if (ok && !audioPath.empty()) ok = audio.Advance();
  while (ok && (video.has || audio.has)) {
    bool writeVideo = video.has && (!audio.has || video.attr.pts <= audio.attr.pts);
    if (writeVideo) {
      r = OH_AVMuxer_WriteSample(muxer, static_cast<uint32_t>(video.outTrack), video.mem, video.attr);
      if (r != AV_ERR_OK) { ok = false; video.err = 3000 + static_cast<int>(r); break; }
      ok = video.Advance();
    } else {
      r = OH_AVMuxer_WriteSample(muxer, static_cast<uint32_t>(audio.outTrack), audio.mem, audio.attr);
      if (r != AV_ERR_OK) { ok = false; audio.err = 3000 + static_cast<int>(r); break; }
      ok = audio.Advance();
    }
  }
  if (ok) {
    r = OH_AVMuxer_Stop(muxer);
    if (r != AV_ERR_OK) { ok = false; video.err = 4000 + static_cast<int>(r); }
  }
  OH_AVMuxer_Destroy(muxer);
  close(outFd);
  if (!ok) {
    unlink(outPath.c_str());
    return reply("ERR:remux_" + std::to_string(video.err ? video.err : audio.err));
  }
  return reply("OK");
}
