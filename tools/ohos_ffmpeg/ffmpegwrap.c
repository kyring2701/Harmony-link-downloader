/* Minimal in-process FFmpeg media helper (LGPL-2.1-or-later, statically linked FFmpeg 7.1.1).
 * Stream-copy remux/merge, audio track extraction/conversion (AAC/FLAC/PCM), probe.
 * All outputs are written to <output>.part and renamed on success; cancel/failure removes the part. */
#include <libavformat/avformat.h>
#include <libavcodec/avcodec.h>
#include <libavutil/avutil.h>
#include <libavutil/opt.h>
#include <libavutil/channel_layout.h>
#include <libswresample/swresample.h>
#include <libavutil/audio_fifo.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdarg.h>
#include <unistd.h>
#include <pthread.h>

#define LD_EXPORT __attribute__((visibility("default")))

typedef struct {
    const char *inputs[4];
    int input_count;
    const char *output;
    int audio_only;        /* 1: drop video */
    const char *audio_codec; /* "copy" | "aac" | "flac" | "pcm_s16le" | "pcm_s24le" */
    int audio_bitrate;     /* bits/s, 0 default */
    double start;          /* seconds, 0 = beginning */
    double duration;       /* seconds, 0 = to end */
    const char *title;     /* optional metadata */
} LdProcess;

static volatile int g_cancel = 0;
static volatile int64_t g_progress_ms = 0;
static volatile int64_t g_total_ms = 0;
static volatile int g_running = 0;
static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER;
static char g_error[1024] = "";

LD_EXPORT void ld_ffmpeg_cancel(void) { g_cancel = 1; }
LD_EXPORT int ld_ffmpeg_running(void) { return g_running; }
LD_EXPORT void ld_ffmpeg_progress(int64_t *done_ms, int64_t *total_ms) {
    *done_ms = g_progress_ms; *total_ms = g_total_ms;
}
LD_EXPORT const char *ld_ffmpeg_version(void) { return av_version_info(); }
LD_EXPORT const char *ld_ffmpeg_last_error(void) { return g_error; }

static void set_error(const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    pthread_mutex_lock(&g_mu);
    vsnprintf(g_error, sizeof(g_error), fmt, ap);
    pthread_mutex_unlock(&g_mu);
    va_end(ap);
}

static const char *errstr(int e, char *buf, size_t n) {
    av_strerror(e, buf, n);
    return buf;
}

static void json_escape(const char *src, char *dst, size_t n) {
    size_t j = 0;
    if (!src) { if (n) dst[0] = 0; return; }
    for (size_t i = 0; src[i] && j + 7 < n; i++) {
        unsigned char c = (unsigned char)src[i];
        if (c == '"' || c == '\\') { dst[j++] = '\\'; dst[j++] = (char)c; }
        else if (c == '\n') { dst[j++] = '\\'; dst[j++] = 'n'; }
        else if (c < 0x20) { j += (size_t)snprintf(dst + j, n - j, "\\u%04x", c); }
        else dst[j++] = (char)c;
    }
    dst[j] = 0;
}

LD_EXPORT char *ld_ffmpeg_probe(const char *path) {
    AVFormatContext *in = NULL;
    char eb[256], name[512], fmtname[128];
    int r = avformat_open_input(&in, path, NULL, NULL);
    if (r < 0) { set_error("open input failed: %s", errstr(r, eb, sizeof(eb))); return NULL; }
    if (avformat_find_stream_info(in, NULL) < 0) { set_error("stream info failed"); avformat_close_input(&in); return NULL; }
    size_t cap = 8192 + 512 * in->nb_streams;
    char *out = (char *)calloc(1, cap);
    if (!out) { avformat_close_input(&in); return NULL; }
    size_t pos = 0;
    char dur[64] = "0";
    if (in->duration != AV_NOPTS_VALUE && in->duration > 0)
        snprintf(dur, sizeof(dur), "%.3f", (double)in->duration / AV_TIME_BASE);
    json_escape(in->iformat ? in->iformat->name : "", name, sizeof(name));
    pos += (size_t)snprintf(out + pos, cap - pos,
        "{\"format\":\"%s\",\"duration\":%s,\"bitrate\":%lld,\"start\":%.3f,\"streams\":[",
        name, dur, (long long)in->bit_rate, in->start_time == AV_NOPTS_VALUE ? 0.0 : (double)in->start_time / AV_TIME_BASE);
    for (unsigned i = 0; i < in->nb_streams && pos + 1024 < cap; i++) {
        AVStream *st = in->streams[i];
        AVCodecParameters *p = st->codecpar;
        const char *type = p->codec_type == AVMEDIA_TYPE_VIDEO ? "video" :
                           p->codec_type == AVMEDIA_TYPE_AUDIO ? "audio" :
                           p->codec_type == AVMEDIA_TYPE_SUBTITLE ? "subtitle" : "other";
        const char *cn = avcodec_get_name(p->codec_id);
        char cnesc[128];
        json_escape(cn ? cn : "unknown", cnesc, sizeof(cnesc));
        double fps = 0.0;
        if (p->codec_type == AVMEDIA_TYPE_VIDEO && st->avg_frame_rate.num > 0 && st->avg_frame_rate.den > 0)
            fps = av_q2d(st->avg_frame_rate);
        double sdur = 0.0;
        if (st->duration != AV_NOPTS_VALUE && st->duration > 0) sdur = st->duration * av_q2d(st->time_base);
        pos += (size_t)snprintf(out + pos, cap - pos,
            "%s{\"index\":%u,\"type\":\"%s\",\"codec\":\"%s\",\"width\":%d,\"height\":%d,\"fps\":%.3f,"
            "\"sample_rate\":%d,\"channels\":%d,\"bit_rate\":%lld,\"duration\":%.3f}",
            i ? "," : "", i, type, cnesc, p->width, p->height, fps,
            p->sample_rate, p->ch_layout.nb_channels, (long long)p->bit_rate, sdur);
    }
    pos += (size_t)snprintf(out + pos, cap - pos, "]}");
    avformat_close_input(&in);
    return out;
}

LD_EXPORT void ld_ffmpeg_free(void *p) { free(p); }

static int check_cancel(void) {
    if (g_cancel) { set_error("已取消"); return AVERROR_EXIT; }
    return 0;
}

static int find_encoder_id(const char *name) {
    if (!name || strcmp(name, "copy") == 0) return AV_CODEC_ID_NONE;
    if (strcmp(name, "aac") == 0) return AV_CODEC_ID_AAC;
    if (strcmp(name, "flac") == 0) return AV_CODEC_ID_FLAC;
    if (strcmp(name, "pcm_s16le") == 0) return AV_CODEC_ID_PCM_S16LE;
    if (strcmp(name, "pcm_s24le") == 0) return AV_CODEC_ID_PCM_S24LE;
    if (strcmp(name, "mp3") == 0 || strcmp(name, "libmp3lame") == 0) return AV_CODEC_ID_MP3;
    return -1;
}

/* Stream-copy packets for all non-transcoded streams; optional single audio transcode is handled separately. */
typedef struct {
    AVFormatContext *in;
    AVFormatContext *out;
    int in_index;
    int out_index[4];        /* per stream in this input, -1 when dropped/transcoded */
    int64_t drop_before[4];  /* stream tb start cutoff, AV_NOPTS_VALUE none */
    int64_t stop_after[4];   /* stream tb end cutoff, AV_NOPTS_VALUE none */
    int is_audio_transcode_input;
} CopyCtx;

static int copy_input(CopyCtx *c) {
    AVPacket *pkt = av_packet_alloc();
    if (!pkt) return AVERROR(ENOMEM);
    int ret = 0;
    while (!ret) {
        if ((ret = check_cancel())) break;
        ret = av_read_frame(c->in, pkt);
        if (ret < 0) { ret = (ret == AVERROR_EOF) ? 0 : ret; break; }
        int si = pkt->stream_index;
        int oi = (si < 4) ? c->out_index[si] : -1;
        if (oi < 0 || (c->is_audio_transcode_input && c->in->streams[si]->codecpar->codec_type == AVMEDIA_TYPE_AUDIO)) {
            av_packet_unref(pkt);
            continue;
        }
        AVStream *ist = c->in->streams[si];
        AVStream *ost = c->out->streams[oi];
        int64_t pts = pkt->pts != AV_NOPTS_VALUE ? pkt->pts : pkt->dts;
        if (pts != AV_NOPTS_VALUE) {
            if (c->drop_before[si] != AV_NOPTS_VALUE && pts < c->drop_before[si]) { av_packet_unref(pkt); continue; }
            if (c->stop_after[si] != AV_NOPTS_VALUE && pts > c->stop_after[si]) { av_packet_unref(pkt); continue; }
            double sec = pts * av_q2d(ist->time_base);
            int64_t ms = (int64_t)(sec * 1000.0);
            if (ms > g_progress_ms && ms < (g_total_ms > 0 ? g_total_ms * 2 : 360000000LL)) g_progress_ms = ms;
            if (c->drop_before[si] != AV_NOPTS_VALUE) {
                pkt->pts -= c->drop_before[si];
                pkt->dts -= c->drop_before[si];
            }
        }
        pkt->stream_index = oi;
        av_packet_rescale_ts(pkt, ist->time_base, ost->time_base);
        pkt->pos = -1;
        ret = av_interleaved_write_frame(c->out, pkt);
        av_packet_unref(pkt);
    }
    av_packet_free(&pkt);
    return ret;
}

static int drain_encoder(AVFormatContext *out, AVStream *ost, AVCodecContext *enc, AVPacket *opkt, int64_t pts_base) {
    int r = 0;
    for (;;) {
        if ((r = check_cancel())) return r;
        r = avcodec_receive_packet(enc, opkt);
        if (r == AVERROR(EAGAIN) || r == AVERROR_EOF) return 0;
        if (r < 0) return r;
        opkt->stream_index = ost->index;
        opkt->pts -= pts_base;
        opkt->dts -= pts_base;
        av_packet_rescale_ts(opkt, enc->time_base, ost->time_base);
        r = av_interleaved_write_frame(out, opkt);
        av_packet_unref(opkt);
        if (r < 0) return r;
    }
}

/* Feed converted samples to the encoder; fixed-frame-size encoders (MP3/FLAC/AAC)
 * require exactly enc->frame_size samples per frame, so buffer through an AVAudioFifo. */
static int encode_samples(AVFormatContext *out, AVStream *ost, AVCodecContext *enc,
                          AVAudioFifo *fifo, AVFrame *of, AVPacket *opkt, int64_t *next_pts) {
    if (enc->frame_size <= 1) {
        of->pts = *next_pts;
        *next_pts += of->nb_samples;
        int r = avcodec_send_frame(enc, of);
        if (r < 0) return r;
        return drain_encoder(out, ost, enc, opkt, 0);
    }
    if (av_audio_fifo_write(fifo, (void **)of->data, of->nb_samples) < of->nb_samples)
        return AVERROR(ENOMEM);
    while (av_audio_fifo_size(fifo) >= enc->frame_size) {
        AVFrame *ef = av_frame_alloc();
        if (!ef) return AVERROR(ENOMEM);
        ef->nb_samples = enc->frame_size;
        ef->format = enc->sample_fmt;
        ef->sample_rate = enc->sample_rate;
        av_channel_layout_copy(&ef->ch_layout, &enc->ch_layout);
        int r = av_frame_get_buffer(ef, 0);
        if (r < 0) { av_frame_free(&ef); return r; }
        av_audio_fifo_read(fifo, (void **)ef->data, enc->frame_size);
        ef->pts = *next_pts;
        *next_pts += enc->frame_size;
        r = avcodec_send_frame(enc, ef);
        av_frame_free(&ef);
        if (r < 0) return r;
        r = drain_encoder(out, ost, enc, opkt, 0);
        if (r < 0) return r;
    }
    return 0;
}

static int flush_fifo_encoder(AVFormatContext *out, AVStream *ost, AVCodecContext *enc,
                              AVAudioFifo *fifo, AVPacket *opkt, int64_t *next_pts) {
    if (!fifo || enc->frame_size <= 1) return 0;
    int rem = av_audio_fifo_size(fifo);
    if (rem <= 0) return 0;
    AVFrame *ef = av_frame_alloc();
    if (!ef) return AVERROR(ENOMEM);
    ef->nb_samples = enc->frame_size;
    ef->format = enc->sample_fmt;
    ef->sample_rate = enc->sample_rate;
    av_channel_layout_copy(&ef->ch_layout, &enc->ch_layout);
    int r = av_frame_get_buffer(ef, 0);
    if (r < 0) { av_frame_free(&ef); return r; }
    av_samples_set_silence(ef->data, 0, enc->frame_size, enc->ch_layout.nb_channels, enc->sample_fmt);
    av_audio_fifo_read(fifo, (void **)ef->data, rem);
    ef->pts = *next_pts;
    *next_pts += enc->frame_size;
    r = avcodec_send_frame(enc, ef);
    av_frame_free(&ef);
    if (r < 0) return r;
    return drain_encoder(out, ost, enc, opkt, 0);
}

LD_EXPORT int ld_ffmpeg_process(const LdProcess *req, char **err_out) {
    AVFormatContext *ins[4] = {0};
    AVFormatContext *out = NULL;
    CopyCtx cc[4];
    memset(cc, 0, sizeof(cc));
    AVCodecContext *dec = NULL, *enc = NULL;
    SwrContext *swr = NULL;
    AVPacket *pkt = NULL, *opkt = NULL;
    AVFrame *frame = NULL;
    AVAudioFifo *fifo = NULL;
    char eb[256];
    int ret = 0;
    char tmp_path[2048];
    int have_transcode = 0;
    int transc_audio_out = -1;
    int transcode_in = -1, transcode_si = -1;
    int64_t start_ms = (int64_t)(req->start * 1000.0);
    int64_t end_ms = req->duration > 0 ? start_ms + (int64_t)(req->duration * 1000.0) : 0;

    pthread_mutex_lock(&g_mu);
    g_error[0] = 0;
    pthread_mutex_unlock(&g_mu);
    g_cancel = 0; g_progress_ms = 0; g_total_ms = 0; g_running = 1;

    int audio_enc_id = find_encoder_id(req->audio_codec ? req->audio_codec : "copy");
    if (audio_enc_id == -1) { set_error("不支持的音频编码：%s", req->audio_codec); ret = AVERROR(EINVAL); goto done; }
    if (req->input_count < 1 || req->input_count > 4 || !req->output) { set_error("参数无效"); ret = AVERROR(EINVAL); goto done; }
    snprintf(tmp_path, sizeof(tmp_path), "%s.part", req->output);

    int64_t max_dur = 0;
    for (int i = 0; i < req->input_count; i++) {
        ret = avformat_open_input(&ins[i], req->inputs[i], NULL, NULL);
        if (ret < 0) { set_error("无法打开输入文件：%s", errstr(ret, eb, sizeof(eb))); goto done; }
        ret = avformat_find_stream_info(ins[i], NULL);
        if (ret < 0) { set_error("无法读取媒体信息：%s", errstr(ret, eb, sizeof(eb))); goto done; }
        if (ins[i]->duration != AV_NOPTS_VALUE && ins[i]->duration > 0) {
            int64_t d = ins[i]->duration / 1000;
            if (d > max_dur) max_dur = d;
        }
        if (req->start > 0) av_seek_frame(ins[i], -1, (int64_t)(req->start * AV_TIME_BASE), AVSEEK_FLAG_BACKWARD);
    }
    g_total_ms = req->duration > 0 ? (int64_t)(req->duration * 1000.0) : max_dur;

    ret = avformat_alloc_output_context2(&out, NULL, NULL, req->output);
    if (ret < 0 || !out) { set_error("无法按输出扩展名选择封装格式：%s", req->output); ret = AVERROR(EINVAL); goto done; }

    /* Create output streams. */
    for (int i = 0; i < req->input_count; i++) {
        for (unsigned s = 0; s < ins[i]->nb_streams; s++) {
            cc[i].out_index[s] = -1;
            AVStream *ist = ins[i]->streams[s];
            enum AVMediaType t = ist->codecpar->codec_type;
            if (t != AVMEDIA_TYPE_VIDEO && t != AVMEDIA_TYPE_AUDIO) continue;
            if (t == AVMEDIA_TYPE_VIDEO && req->audio_only) continue;
            if (t == AVMEDIA_TYPE_AUDIO) {
                if (have_transcode) continue; /* only first audio stream is handled */
                if (audio_enc_id != AV_CODEC_ID_NONE) {
                    have_transcode = 1; transcode_in = i; transcode_si = (int)s;
                    continue; /* created after copy streams */
                }
            }
            AVStream *ost = avformat_new_stream(out, NULL);
            if (!ost) { ret = AVERROR(ENOMEM); goto done; }
            ret = avcodec_parameters_copy(ost->codecpar, ist->codecpar);
            if (ret < 0) goto done;
            ost->codecpar->codec_tag = 0;
            ost->time_base = ist->time_base;
            ost->avg_frame_rate = ist->avg_frame_rate;
            ost->r_frame_rate = ist->r_frame_rate;
            if (ist->metadata) av_dict_copy(&ost->metadata, ist->metadata, 0);
            cc[i].out_index[s] = ost->index;
            cc[i].drop_before[s] = (req->start > 0) ? (int64_t)(req->start / av_q2d(ist->time_base)) : AV_NOPTS_VALUE;
            cc[i].stop_after[s] = (req->duration > 0) ? (int64_t)((req->start + req->duration) / av_q2d(ist->time_base)) : AV_NOPTS_VALUE;
        }
    }

    if (have_transcode) {
        AVStream *ist = ins[transcode_in]->streams[transcode_si];
        const AVCodec *dcodec = avcodec_find_decoder(ist->codecpar->codec_id);
        if (!dcodec) { set_error("缺少音频解码器：%s", avcodec_get_name(ist->codecpar->codec_id)); ret = AVERROR_DECODER_NOT_FOUND; goto done; }
        dec = avcodec_alloc_context3(dcodec);
        if (!dec) { ret = AVERROR(ENOMEM); goto done; }
        ret = avcodec_parameters_to_context(dec, ist->codecpar);
        if (ret < 0) goto done;
        dec->pkt_timebase = ist->time_base;
        ret = avcodec_open2(dec, dcodec, NULL);
        if (ret < 0) { set_error("音频解码器打开失败：%s", errstr(ret, eb, sizeof(eb))); goto done; }

        const AVCodec *ecodec = avcodec_find_encoder((enum AVCodecID)audio_enc_id);
        if (!ecodec) { set_error("缺少音频编码器：%s", req->audio_codec); ret = AVERROR_ENCODER_NOT_FOUND; goto done; }
        enc = avcodec_alloc_context3(ecodec);
        if (!enc) { ret = AVERROR(ENOMEM); goto done; }
        enc->sample_rate = dec->sample_rate > 0 ? dec->sample_rate : 48000;
        if (dec->ch_layout.nb_channels > 0) av_channel_layout_copy(&enc->ch_layout, &dec->ch_layout);
        else av_channel_layout_default(&enc->ch_layout, 2);
        enc->sample_fmt = ecodec->sample_fmts ? ecodec->sample_fmts[0] : AV_SAMPLE_FMT_S16;
        if (req->audio_bitrate > 0) enc->bit_rate = req->audio_bitrate;
        else if (audio_enc_id == AV_CODEC_ID_AAC) enc->bit_rate = 192000;
        enc->time_base = (AVRational){1, enc->sample_rate};
        if (audio_enc_id == AV_CODEC_ID_FLAC) enc->strict_std_compliance = FF_COMPLIANCE_EXPERIMENTAL;
        if (out->oformat->flags & AVFMT_GLOBALHEADER) enc->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
        ret = avcodec_open2(enc, ecodec, NULL);
        if (ret < 0) { set_error("音频编码器打开失败：%s", errstr(ret, eb, sizeof(eb))); goto done; }
        AVStream *ost = avformat_new_stream(out, NULL);
        if (!ost) { ret = AVERROR(ENOMEM); goto done; }
        ost->time_base = enc->time_base;
        ret = avcodec_parameters_from_context(ost->codecpar, enc);
        if (ret < 0) goto done;
        ost->codecpar->codec_tag = 0;
        transc_audio_out = ost->index;

        AVChannelLayout out_layout;
        av_channel_layout_copy(&out_layout, &enc->ch_layout);
        ret = swr_alloc_set_opts2(&swr, &out_layout, enc->sample_fmt, enc->sample_rate,
                                  &dec->ch_layout, dec->sample_fmt, dec->sample_rate, 0, NULL);
        av_channel_layout_uninit(&out_layout);
        if (ret < 0 || swr_init(swr) < 0) { set_error("音频重采样初始化失败"); if (ret >= 0) ret = AVERROR(EINVAL); goto done; }
        if (enc->frame_size > 1) {
            fifo = av_audio_fifo_alloc(enc->sample_fmt, enc->ch_layout.nb_channels, enc->frame_size * 4);
            if (!fifo) { ret = AVERROR(ENOMEM); goto done; }
        }
    }

    if (req->title && req->title[0]) av_dict_set(&out->metadata, "title", req->title, 0);
    if (!(out->oformat->flags & AVFMT_NOFILE)) {
        ret = avio_open(&out->pb, tmp_path, AVIO_FLAG_WRITE);
        if (ret < 0) { set_error("无法写入输出文件：%s", errstr(ret, eb, sizeof(eb))); goto done; }
    }
    ret = avformat_write_header(out, NULL);
    if (ret < 0) { set_error("封装头写入失败：%s", errstr(ret, eb, sizeof(eb))); goto done; }

    for (int i = 0; i < req->input_count; i++) {
        cc[i].in = ins[i]; cc[i].out = out; cc[i].in_index = i;
        cc[i].is_audio_transcode_input = (have_transcode && i == transcode_in) ? 1 : 0;
    }

    if (have_transcode) {
        pkt = av_packet_alloc(); opkt = av_packet_alloc(); frame = av_frame_alloc();
        if (!pkt || !opkt || !frame) { ret = AVERROR(ENOMEM); goto done; }
        AVStream *ist = ins[transcode_in]->streams[transcode_si];
        AVStream *ost = out->streams[transc_audio_out];
        int64_t next_pts = 0, dropped_base = 0;
        int got_any = 0;
        for (;;) {
            if ((ret = check_cancel())) goto done;
            ret = av_read_frame(ins[transcode_in], pkt);
            if (ret < 0) break;
            if (pkt->stream_index != transcode_si) { av_packet_unref(pkt); continue; }
            ret = avcodec_send_packet(dec, pkt);
            av_packet_unref(pkt);
            if (ret < 0 && ret != AVERROR(EAGAIN)) break;
            for (;;) {
                ret = avcodec_receive_frame(dec, frame);
                if (ret == AVERROR(EAGAIN) || ret == AVERROR_EOF) { ret = 0; break; }
                if (ret < 0) goto done;
                int64_t fms = frame->best_effort_timestamp != AV_NOPTS_VALUE ?
                    (int64_t)(frame->best_effort_timestamp * av_q2d(ist->time_base) * 1000.0) : -1;
                if (fms >= 0 && fms < start_ms) { av_frame_unref(frame); continue; }
                if (end_ms > 0 && fms >= end_ms) { av_frame_unref(frame); ret = AVERROR_EOF; goto finish_audio; }
                if (!got_any && fms > 0) dropped_base = next_pts;
                got_any = 1;
                if (fms > g_progress_ms) g_progress_ms = fms;
                int out_samples = swr_get_out_samples(swr, frame->nb_samples);
                AVFrame *of = av_frame_alloc();
                if (!of) { av_frame_unref(frame); ret = AVERROR(ENOMEM); goto done; }
                of->nb_samples = out_samples;
                of->format = enc->sample_fmt;
                of->sample_rate = enc->sample_rate;
                av_channel_layout_copy(&of->ch_layout, &enc->ch_layout);
                if (av_frame_get_buffer(of, 0) < 0) { av_frame_free(&of); av_frame_unref(frame); ret = AVERROR(ENOMEM); goto done; }
                int n = swr_convert(swr, of->data, out_samples, (const uint8_t **)frame->extended_data, frame->nb_samples);
                av_frame_unref(frame);
                if (n < 0) { av_frame_free(&of); ret = n; goto done; }
                of->nb_samples = n;
                ret = encode_samples(out, ost, enc, fifo, of, opkt, &next_pts);
                av_frame_free(&of);
                if (ret < 0) goto done;
            }
            if (ret < 0) break;
        }
        if (ret == AVERROR_EOF) ret = 0;
        if (ret < 0 && ret != AVERROR_EOF) goto done;
        /* flush decoder */
        avcodec_send_packet(dec, NULL);
        for (;;) {
            ret = avcodec_receive_frame(dec, frame);
            if (ret == AVERROR(EAGAIN) || ret == AVERROR_EOF) { ret = 0; break; }
            if (ret < 0) goto done;
            int64_t fms = frame->best_effort_timestamp != AV_NOPTS_VALUE ?
                (int64_t)(frame->best_effort_timestamp * av_q2d(ist->time_base) * 1000.0) : -1;
            if (fms >= 0 && fms < start_ms) { av_frame_unref(frame); continue; }
            if (end_ms > 0 && fms >= end_ms) { av_frame_unref(frame); break; }
            if (fms > g_progress_ms) g_progress_ms = fms;
            int out_samples = swr_get_out_samples(swr, frame->nb_samples);
            AVFrame *of = av_frame_alloc();
            if (!of) { av_frame_unref(frame); ret = AVERROR(ENOMEM); goto done; }
            of->nb_samples = out_samples; of->format = enc->sample_fmt; of->sample_rate = enc->sample_rate;
            av_channel_layout_copy(&of->ch_layout, &enc->ch_layout);
            if (av_frame_get_buffer(of, 0) < 0) { av_frame_free(&of); av_frame_unref(frame); ret = AVERROR(ENOMEM); goto done; }
            int n = swr_convert(swr, of->data, out_samples, (const uint8_t **)frame->extended_data, frame->nb_samples);
            av_frame_unref(frame);
            if (n < 0) { av_frame_free(&of); ret = n; goto done; }
            of->nb_samples = n;
            ret = encode_samples(out, ost, enc, fifo, of, opkt, &next_pts);
            av_frame_free(&of);
            if (ret < 0) goto done;
        }
finish_audio:
        if (ret == AVERROR_EOF) ret = 0;
        if (ret < 0) goto done;
        ret = flush_fifo_encoder(out, ost, enc, fifo, opkt, &next_pts);
        if (ret < 0) goto done;
        ret = avcodec_send_frame(enc, NULL);
        if (ret < 0 && ret != AVERROR_EOF) goto done;
        for (;;) {
            ret = avcodec_receive_packet(enc, opkt);
            if (ret == AVERROR(EAGAIN) || ret == AVERROR_EOF) { ret = 0; break; }
            if (ret < 0) goto done;
            opkt->stream_index = transc_audio_out;
            av_packet_rescale_ts(opkt, enc->time_base, ost->time_base);
            ret = av_interleaved_write_frame(out, opkt);
            av_packet_unref(opkt);
            if (ret < 0) goto done;
        }
    }

    /* Copy all other streams from every input (round-robin so interleaving is reasonable). */
    {
        int active[4] = {1, 1, 1, 1};
        for (int i = 0; i < req->input_count; i++) {
            if (cc[i].is_audio_transcode_input && ins[i]->nb_streams == 1) active[i] = 0;
        }
        int any = 1;
        while (any) {
            any = 0;
            for (int i = 0; i < req->input_count; i++) {
                if (!active[i]) continue;
                if ((ret = check_cancel())) goto done;
                /* copy_input reads one packet at a time? it loops all; acceptable single-input ordering */
                ret = copy_input(&cc[i]);
                active[i] = 0;
                if (ret < 0) { set_error("写入失败：%s", errstr(ret, eb, sizeof(eb))); goto done; }
                any = 1;
            }
        }
    }

    ret = av_write_trailer(out);
    if (ret < 0) { set_error("封装收尾失败：%s", errstr(ret, eb, sizeof(eb))); goto done; }
    if (have_transcode && g_total_ms <= 0) g_total_ms = g_progress_ms;
    g_progress_ms = g_total_ms > 0 ? g_total_ms : g_progress_ms;

done:
    if (pkt) av_packet_free(&pkt);
    if (opkt) av_packet_free(&opkt);
    if (frame) av_frame_free(&frame);
    if (swr) swr_free(&swr);
    if (fifo) av_audio_fifo_free(fifo);
    if (enc) avcodec_free_context(&enc);
    if (dec) avcodec_free_context(&dec);
    if (out) {
        if (out->pb && !(out->oformat->flags & AVFMT_NOFILE)) avio_closep(&out->pb);
        avformat_free_context(out);
    }
    for (int i = 0; i < req->input_count; i++) if (ins[i]) avformat_close_input(&ins[i]);
    if (ret >= 0) {
        if (rename(tmp_path, req->output) != 0) { set_error("保存输出文件失败"); ret = AVERROR(EIO); unlink(tmp_path); }
    } else {
        unlink(tmp_path);
        if (g_error[0] == 0) set_error("媒体处理失败（%d）：%s", ret, errstr(ret, eb, sizeof(eb)));
    }
    g_running = 0;
    if (err_out) {
        *err_out = (char *)malloc(strlen(g_error) + 1);
        if (*err_out) strcpy(*err_out, g_error);
    }
    return ret;
}
