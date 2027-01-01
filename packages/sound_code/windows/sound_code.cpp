// Samples (16 bits, one channel) to AAC and back, with Media Foundation.
// Every function may be called from any thread. Below zero: what Windows said.
#include <windows.h>

#include <mfapi.h>
#include <mferror.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <shlwapi.h>
#include <wrl/client.h>

#include <algorithm>
#include <map>
#include <memory>
#include <mutex>
#include <vector>

using Microsoft::WRL::ComPtr;
#define OUT_ extern "C" __declspec(dllexport)
#define TRY_(x) { const HRESULT hr_ = (x); if (FAILED(hr_)) return hr_; }

namespace {

// Threads come and go beneath Dart: all of them belong to the one free-threaded
// apartment for as long as this library is there.
HRESULT Ready() {
  static std::once_flag once;
  static HRESULT got = S_OK;
  std::call_once(once, [] {
    CO_MTA_USAGE_COOKIE cookie;
    got = CoIncrementMTAUsage(&cookie);
    if (SUCCEEDED(got)) got = MFStartup(MF_VERSION, MFSTARTUP_LITE);
  });
  return got;
}

struct ToFile {
  std::mutex busy;
  ComPtr<IMFSinkWriter> out;
  DWORD stream = 0;
  int rate = 0;
  LONGLONG samples = 0;

  HRESULT Begin(const wchar_t* path, int r, int bits) {
    rate = r;
    ComPtr<IMFAttributes> how;
    TRY_(MFCreateAttributes(&how, 2));
    TRY_(how->SetGUID(MF_TRANSCODE_CONTAINERTYPE, MFTranscodeContainerType_ADTS));
    TRY_(how->SetUINT32(MF_SINK_WRITER_DISABLE_THROTTLING, TRUE));
    TRY_(MFCreateSinkWriterFromURL(path, nullptr, how.Get(), &out));
    ComPtr<IMFMediaType> to, from;
    TRY_(MFCreateMediaType(&to));
    TRY_(to->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio));
    TRY_(to->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_AAC));
    TRY_(to->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, rate));
    TRY_(to->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, 1));
    TRY_(to->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 16));
    // Windows knows these four sizes and no others.
    UINT32 each = 12000;
    for (const UINT32 a : {16000u, 20000u, 24000u}) if (a * 8 <= static_cast<UINT32>(bits)) each = a;
    TRY_(to->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, each));
    TRY_(out->AddStream(to.Get(), &stream));
    TRY_(MFCreateMediaType(&from));
    TRY_(from->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio));
    TRY_(from->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_PCM));
    TRY_(from->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, rate));
    TRY_(from->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, 1));
    TRY_(from->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 16));
    TRY_(from->SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT, 2));
    TRY_(from->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, rate * 2));
    TRY_(out->SetInputMediaType(stream, from.Get(), nullptr));
    return out->BeginWriting();
  }

  HRESULT Add(const BYTE* pcm, DWORD n) {
    if (n < 2) return S_OK;
    ComPtr<IMFMediaBuffer> b;
    TRY_(MFCreateMemoryBuffer(n, &b));
    BYTE* to = nullptr;
    TRY_(b->Lock(&to, nullptr, nullptr));
    memcpy(to, pcm, n);
    b->Unlock();
    TRY_(b->SetCurrentLength(n));
    ComPtr<IMFSample> s;
    TRY_(MFCreateSample(&s));
    TRY_(s->AddBuffer(b.Get()));
    TRY_(s->SetSampleTime(samples * 10000000 / rate));
    TRY_(s->SetSampleDuration(static_cast<LONGLONG>(n / 2) * 10000000 / rate));
    samples += n / 2;
    return out->WriteSample(stream, s.Get());
  }
};

struct FromMemory {
  std::mutex busy;
  ComPtr<IMFSourceReader> in;
  UINT32 rate = 0, channels = 1;
  LONGLONG length = 0;
  static constexpr DWORD sound = static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM);

  HRESULT Open(const BYTE* bytes, UINT n) {
    ComPtr<IStream> s;
    s.Attach(SHCreateMemStream(bytes, n));
    if (!s) return E_OUTOFMEMORY;
    ComPtr<IMFByteStream> b;
    TRY_(MFCreateMFByteStreamOnStream(s.Get(), &b));
    TRY_(MFCreateSourceReaderFromByteStream(b.Get(), nullptr, &in));
    TRY_(in->SetStreamSelection(static_cast<DWORD>(MF_SOURCE_READER_ALL_STREAMS), FALSE));
    TRY_(in->SetStreamSelection(sound, TRUE));
    ComPtr<IMFMediaType> want;
    TRY_(MFCreateMediaType(&want));
    TRY_(want->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio));
    TRY_(want->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_PCM));
    TRY_(want->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 16));
    TRY_(in->SetCurrentMediaType(sound, nullptr, want.Get()));
    TRY_(Kind());
    PROPVARIANT v;
    PropVariantInit(&v);
    if (SUCCEEDED(in->GetPresentationAttribute(static_cast<DWORD>(MF_SOURCE_READER_MEDIASOURCE), MF_PD_DURATION, &v))) length = static_cast<LONGLONG>(v.uhVal.QuadPart);
    PropVariantClear(&v);
    return S_OK;
  }

  HRESULT Kind() {
    ComPtr<IMFMediaType> is;
    TRY_(in->GetCurrentMediaType(sound, &is));
    TRY_(is->GetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, &rate));
    return is->GetUINT32(MF_MT_AUDIO_NUM_CHANNELS, &channels);
  }

  // From and to in hundreds of nanoseconds; gives how many bytes there were.
  HRESULT Read(LONGLONG from, LONGLONG to, BYTE* out, int room, int* had) {
    *had = 0;
    PROPVARIANT p;
    PropVariantInit(&p);
    p.vt = VT_I8;
    p.hVal.QuadPart = std::max<LONGLONG>(0, from - 2000000);
    // After the end there's nothing; asked for that, Windows calls it a mistake.
    if (length > 0 && from >= length) return S_OK;
    const HRESULT there = in->SetCurrentPosition(GUID_NULL, p);
    if (there == MF_E_INVALID_POSITION) return S_OK;
    TRY_(there);
    auto* w = reinterpret_cast<short*>(out);
    const int most = room / 2;
    int n = 0;
    while (true) {
      DWORD flags = 0;
      LONGLONG at = 0;
      ComPtr<IMFSample> s;
      TRY_(in->ReadSample(sound, 0, nullptr, &flags, &at, &s));
      if (flags & MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED) TRY_(Kind());
      if (flags & MF_SOURCE_READERF_ENDOFSTREAM) break;
      if (!s) continue;
      if (at >= to) break;
      ComPtr<IMFMediaBuffer> b;
      TRY_(s->ConvertToContiguousBuffer(&b));
      BYTE* d = nullptr;
      DWORD size = 0;
      TRY_(b->Lock(&d, nullptr, &size));
      const auto* q = reinterpret_cast<const short*>(d);
      const LONGLONG frames = size / 2 / channels;
      const LONGLONG a = std::clamp<LONGLONG>((from - at) * rate / 10000000, 0, frames);
      const LONGLONG z = std::clamp<LONGLONG>((to - at) * rate / 10000000, 0, frames);
      for (LONGLONG i = a; i < z && n < most; i++) {
        int sum = 0;
        for (UINT32 c = 0; c < channels; c++) sum += q[i * channels + c];
        w[n++] = static_cast<short>(sum / static_cast<int>(channels));
      }
      b->Unlock();
      if (n >= most) break;
    }
    *had = n * 2;
    return S_OK;
  }
};

std::mutex all;
int next_id = 1;
std::map<int, std::shared_ptr<ToFile>> files;
std::map<int, std::shared_ptr<FromMemory>> sounds;

template <class T>
std::shared_ptr<T> Find(std::map<int, std::shared_ptr<T>>& in, int id) {
  std::lock_guard<std::mutex> l(all);
  const auto i = in.find(id);
  return i == in.end() ? nullptr : i->second;
}

}  // namespace

OUT_ int sc_begin(const wchar_t* path, int rate, int bits) {
  TRY_(Ready());
  auto f = std::make_shared<ToFile>();
  TRY_(f->Begin(path, rate, bits));
  std::lock_guard<std::mutex> l(all);
  files[next_id] = f;
  return next_id++;
}

OUT_ int sc_add(int id, const unsigned char* pcm, int n) {
  const auto f = Find(files, id);
  if (!f) return E_HANDLE;
  std::lock_guard<std::mutex> l(f->busy);
  TRY_(f->Add(pcm, static_cast<DWORD>(n)));
  return 0;
}

OUT_ int sc_end(int id) {
  const auto f = Find(files, id);
  if (!f) return 0;
  {
    std::lock_guard<std::mutex> l(all);
    files.erase(id);
  }
  std::lock_guard<std::mutex> l(f->busy);
  TRY_(f->out->Finalize());
  return 0;
}

OUT_ int sc_open(const unsigned char* bytes, int n, int* about) {
  TRY_(Ready());
  auto s = std::make_shared<FromMemory>();
  TRY_(s->Open(bytes, static_cast<UINT>(n)));
  about[0] = static_cast<int>(s->rate);
  about[1] = static_cast<int>(s->length / 10000);
  std::lock_guard<std::mutex> l(all);
  sounds[next_id] = s;
  return next_id++;
}

OUT_ int sc_rate(int id) {
  const auto s = Find(sounds, id);
  return s ? static_cast<int>(s->rate) : 48000;
}

OUT_ int sc_read(int id, int from, int to, unsigned char* out, int room) {
  const auto s = Find(sounds, id);
  if (!s) return E_HANDLE;
  std::lock_guard<std::mutex> l(s->busy);
  int had = 0;
  TRY_(s->Read(from * 10000LL, to * 10000LL, out, room, &had));
  return had;
}

OUT_ void sc_close(int id) {
  std::lock_guard<std::mutex> l(all);
  sounds.erase(id);
}
