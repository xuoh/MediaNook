#include "smtc_bridge.h"

#include <roapi.h>
#include <shcore.h>
#include <SystemMediaTransportControlsInterop.h>
#include <windows.media.h>
#include <windows.storage.streams.h>
#include <winstring.h>
#include <wrl/client.h>
#include <wrl/event.h>

#include <string>

namespace {

using ABI::Windows::Foundation::ITypedEventHandler;
using ABI::Windows::Media::ISystemMediaTransportControls;
using ABI::Windows::Media::ISystemMediaTransportControlsButtonPressedEventArgs;
using ABI::Windows::Media::ISystemMediaTransportControlsDisplayUpdater;
using ABI::Windows::Media::IMusicDisplayProperties;
using ABI::Windows::Media::IMusicDisplayProperties2;
using ABI::Windows::Media::IVideoDisplayProperties;
using ABI::Windows::Media::MediaPlaybackStatus;
using ABI::Windows::Media::MediaPlaybackType;
using ABI::Windows::Media::SystemMediaTransportControls;
using ABI::Windows::Media::SystemMediaTransportControlsButton;
using ABI::Windows::Media::SystemMediaTransportControlsButtonPressedEventArgs;
using ABI::Windows::Storage::Streams::IRandomAccessStream;
using ABI::Windows::Storage::Streams::IRandomAccessStreamReference;
using ABI::Windows::Storage::Streams::IRandomAccessStreamReferenceStatics;
using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;

// Exception-free RAII wrapper for WinRT HSTRING.
class ScopedHString {
 public:
  ScopedHString() = default;
  explicit ScopedHString(const std::wstring& value) {
    if (!value.empty()) {
      ::WindowsCreateString(value.c_str(), static_cast<UINT32>(value.size()),
                            &value_);
    } else {
      ::WindowsCreateString(L"", 0, &value_);
    }
  }
  explicit ScopedHString(const wchar_t* literal) {
    if (literal != nullptr) {
      ::WindowsCreateString(literal, static_cast<UINT32>(::wcslen(literal)),
                            &value_);
    }
  }
  ~ScopedHString() {
    if (value_ != nullptr) {
      ::WindowsDeleteString(value_);
    }
  }

  ScopedHString(const ScopedHString&) = delete;
  ScopedHString& operator=(const ScopedHString&) = delete;

  HSTRING get() const { return value_; }

 private:
  HSTRING value_ = nullptr;
};

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  const int needed = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) return std::wstring();
  std::wstring out(static_cast<size_t>(needed), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        out.data(), needed);
  return out;
}

}  // namespace

struct SmtcBridge::Impl {
  HWND hwnd = nullptr;
  ComPtr<ISystemMediaTransportControls> smtc;
  EventRegistrationToken button_token{};
  bool has_button_token = false;
  std::string last_cover_path;
};

SmtcBridge::SmtcBridge() : impl_(std::make_unique<Impl>()) {}

SmtcBridge::~SmtcBridge() { Shutdown(); }

bool SmtcBridge::Initialize(HWND hwnd) {
  if (!impl_ || hwnd == nullptr) return false;
  impl_->hwnd = hwnd;

  ScopedHString class_id(
      RuntimeClass_Windows_Media_SystemMediaTransportControls);
  ComPtr<ISystemMediaTransportControlsInterop> interop;
  HRESULT hr = ::RoGetActivationFactory(class_id.get(), IID_PPV_ARGS(&interop));
  if (FAILED(hr) || !interop) {
    return false;
  }

  hr = interop->GetForWindow(hwnd, IID_PPV_ARGS(&impl_->smtc));
  if (FAILED(hr) || !impl_->smtc) {
    return false;
  }

  HWND target_hwnd = hwnd;
  auto handler = Callback<
      ITypedEventHandler<SystemMediaTransportControls*,
                         SystemMediaTransportControlsButtonPressedEventArgs*>>(
      [target_hwnd](
          ISystemMediaTransportControls*,
          ISystemMediaTransportControlsButtonPressedEventArgs* args)
          -> HRESULT {
        if (args == nullptr || target_hwnd == nullptr) return S_OK;
        SystemMediaTransportControlsButton button =
            ABI::Windows::Media::SystemMediaTransportControlsButton_Play;
        if (FAILED(args->get_Button(&button))) return S_OK;

        WPARAM cmd = 0;
        switch (button) {
          case ABI::Windows::Media::SystemMediaTransportControlsButton_Play:
            cmd = static_cast<WPARAM>(SmtcCommandId::kPlay);
            break;
          case ABI::Windows::Media::SystemMediaTransportControlsButton_Pause:
            cmd = static_cast<WPARAM>(SmtcCommandId::kPause);
            break;
          case ABI::Windows::Media::SystemMediaTransportControlsButton_Stop:
            cmd = static_cast<WPARAM>(SmtcCommandId::kStop);
            break;
          case ABI::Windows::Media::SystemMediaTransportControlsButton_Next:
            cmd = static_cast<WPARAM>(SmtcCommandId::kNext);
            break;
          case ABI::Windows::Media::SystemMediaTransportControlsButton_Previous:
            cmd = static_cast<WPARAM>(SmtcCommandId::kPrevious);
            break;
          default:
            break;
        }
        if (cmd != 0) {
          ::PostMessageW(target_hwnd, kWmSmtcCommand, cmd, 0);
        }
        return S_OK;
      });

  if (handler) {
    hr = impl_->smtc->add_ButtonPressed(handler.Get(), &impl_->button_token);
    if (SUCCEEDED(hr)) {
      impl_->has_button_token = true;
    }
  }

  // Keep SMTC disabled until active audio/video playback begins.
  impl_->smtc->put_IsEnabled(FALSE);
  return true;
}

void SmtcBridge::Shutdown() {
  if (!impl_) return;
  if (impl_->smtc) {
    if (impl_->has_button_token) {
      impl_->smtc->remove_ButtonPressed(impl_->button_token);
      impl_->has_button_token = false;
    }
    impl_->smtc->put_IsEnabled(FALSE);
    impl_->smtc.Reset();
  }
  impl_->hwnd = nullptr;
  impl_->last_cover_path.clear();
}

void SmtcBridge::UpdateMetadata(const SmtcMetadata& metadata) {
  if (!impl_ || !impl_->smtc) return;

  impl_->smtc->put_IsEnabled(TRUE);
  impl_->smtc->put_IsPlayEnabled(TRUE);
  impl_->smtc->put_IsPauseEnabled(TRUE);
  impl_->smtc->put_IsStopEnabled(TRUE);
  impl_->smtc->put_IsNextEnabled(metadata.can_next ? TRUE : FALSE);
  impl_->smtc->put_IsPreviousEnabled(metadata.can_previous ? TRUE : FALSE);
  impl_->smtc->put_PlaybackStatus(
      metadata.is_playing
          ? ABI::Windows::Media::MediaPlaybackStatus_Playing
          : ABI::Windows::Media::MediaPlaybackStatus_Paused);

  ComPtr<ISystemMediaTransportControlsDisplayUpdater> updater;
  if (FAILED(impl_->smtc->get_DisplayUpdater(&updater)) || !updater) {
    return;
  }

  const MediaPlaybackType media_type =
      metadata.is_video ? ABI::Windows::Media::MediaPlaybackType_Video
                        : ABI::Windows::Media::MediaPlaybackType_Music;
  updater->put_Type(media_type);

  ScopedHString title_hstr(Utf16FromUtf8(metadata.title));
  ScopedHString artist_hstr(Utf16FromUtf8(metadata.artist));
  ScopedHString album_hstr(Utf16FromUtf8(metadata.album));

  if (metadata.is_video) {
    ComPtr<IVideoDisplayProperties> video_props;
    if (SUCCEEDED(updater->get_VideoProperties(&video_props)) && video_props) {
      video_props->put_Title(title_hstr.get());
      video_props->put_Subtitle(artist_hstr.get());
    }
  } else {
    ComPtr<IMusicDisplayProperties> music_props;
    if (SUCCEEDED(updater->get_MusicProperties(&music_props)) && music_props) {
      music_props->put_Title(title_hstr.get());
      music_props->put_Artist(artist_hstr.get());
      ComPtr<IMusicDisplayProperties2> music_props2;
      if (SUCCEEDED(music_props.As(&music_props2)) && music_props2) {
        music_props2->put_AlbumTitle(album_hstr.get());
      }
    }
  }

  if (metadata.cover_path != impl_->last_cover_path) {
    impl_->last_cover_path = metadata.cover_path;
    if (metadata.cover_path.empty()) {
      updater->put_Thumbnail(nullptr);
    } else {
      const std::wstring wide_path = Utf16FromUtf8(metadata.cover_path);
      ComPtr<IRandomAccessStream> stream;
      // 0 == ABI::Windows::Storage::FileAccessMode_Read
      if (!wide_path.empty() &&
          SUCCEEDED(::CreateRandomAccessStreamOnFile(
              wide_path.c_str(), 0, IID_PPV_ARGS(&stream))) &&
          stream) {
        ScopedHString stream_ref_class(
            RuntimeClass_Windows_Storage_Streams_RandomAccessStreamReference);
        ComPtr<IRandomAccessStreamReferenceStatics> statics;
        if (SUCCEEDED(::RoGetActivationFactory(stream_ref_class.get(),
                                               IID_PPV_ARGS(&statics))) &&
            statics) {
          ComPtr<IRandomAccessStreamReference> thumb_ref;
          if (SUCCEEDED(statics->CreateFromStream(stream.Get(), &thumb_ref)) &&
              thumb_ref) {
            updater->put_Thumbnail(thumb_ref.Get());
          }
        }
      } else {
        updater->put_Thumbnail(nullptr);
      }
    }
  }

  updater->Update();
}

void SmtcBridge::ClearMetadata() {
  if (!impl_ || !impl_->smtc) return;
  impl_->last_cover_path.clear();
  impl_->smtc->put_PlaybackStatus(
      ABI::Windows::Media::MediaPlaybackStatus_Closed);
  impl_->smtc->put_IsEnabled(FALSE);
  ComPtr<ISystemMediaTransportControlsDisplayUpdater> updater;
  if (SUCCEEDED(impl_->smtc->get_DisplayUpdater(&updater)) && updater) {
    updater->ClearAll();
    updater->Update();
  }
}
