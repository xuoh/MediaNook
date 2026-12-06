#include <windows.h>
#include <roapi.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Media.SpeechSynthesis.h>
#include <winrt/Windows.Storage.Streams.h>
#include <winrt/Windows.Data.Json.h>
#include <cstring>

using namespace winrt;
using namespace winrt::Windows::Media::SpeechSynthesis;
using namespace winrt::Windows::Storage::Streams;

extern "C" __declspec(dllexport) HRESULT medianook_speech(
    const char* text, const char* voice, uint8_t** output, uint32_t* size) noexcept {
  if (!output || !size) return E_POINTER;
  *output = nullptr;
  *size = 0;
  const HRESULT apartment = ::RoInitialize(RO_INIT_MULTITHREADED);
  const bool should_uninit = SUCCEEDED(apartment);
  if (FAILED(apartment) && apartment != RPC_E_CHANGED_MODE) {
    return apartment;
  }
  HRESULT status = S_OK;
  try {
    SpeechSynthesizer synth;
    if (!text) {
      winrt::Windows::Data::Json::JsonArray names;
      for (const auto& item : SpeechSynthesizer::AllVoices()) {
        names.Append(winrt::Windows::Data::Json::JsonValue::CreateStringValue(item.DisplayName()));
      }
      const auto json = to_string(names.Stringify());
      *size = static_cast<uint32_t>(json.size());
      *output = static_cast<uint8_t*>(CoTaskMemAlloc(*size));
      if (!*output) throw std::bad_alloc();
      std::memcpy(*output, json.data(), *size);
    } else {
      if (voice && *voice) {
        bool found = false;
        const auto target = to_hstring(voice);
        for (const auto& item : SpeechSynthesizer::AllVoices()) {
          if (item.DisplayName() == target || item.Id() == target) {
            synth.Voice(item);
            found = true;
            break;
          }
        }
        if (!found) throw hresult_invalid_argument();
      }
      auto stream = synth.SynthesizeTextToStreamAsync(to_hstring(text)).get();
      if (stream.Size() == 0 || stream.Size() > 8 * 1024 * 1024) throw hresult_invalid_argument();
      *size = static_cast<uint32_t>(stream.Size());
      DataReader reader(stream.GetInputStreamAt(0));
      if (reader.LoadAsync(*size).get() != *size) throw hresult_error(E_FAIL);
      *output = static_cast<uint8_t*>(CoTaskMemAlloc(*size));
      if (!*output) throw std::bad_alloc();
      reader.ReadBytes(array_view<uint8_t>(*output, *output + *size));
    }
  } catch (...) {
    if (*output) {
      CoTaskMemFree(*output);
      *output = nullptr;
    }
    *size = 0;
    status = to_hresult();
  }
  if (should_uninit) {
    ::RoUninitialize();
  }
  return status;
}

extern "C" __declspec(dllexport) void medianook_speech_free(uint8_t* memory) noexcept {
  CoTaskMemFree(memory);
}
