/** Original line icon set; resources have light/dark variants under resources/{base,dark}/media. */
export function iconRes(name: string): Resource {
  switch (name) {
    case 'home': return $r('app.media.ic_home');
    case 'tasks': return $r('app.media.ic_tasks');
    case 'files': return $r('app.media.ic_files');
    case 'user': return $r('app.media.ic_user');
    case 'link': return $r('app.media.ic_link');
    case 'paste': return $r('app.media.ic_paste');
    case 'close': return $r('app.media.ic_close');
    case 'play': return $r('app.media.ic_play');
    case 'pause': return $r('app.media.ic_pause');
    case 'trash': return $r('app.media.ic_trash');
    case 'settings': return $r('app.media.ic_settings');
    case 'history': return $r('app.media.ic_history');
    case 'star': return $r('app.media.ic_star');
    case 'media': return $r('app.media.ic_media');
    case 'network': return $r('app.media.ic_network');
    case 'appearance': return $r('app.media.ic_appearance');
    case 'help': return $r('app.media.ic_help');
    case 'back': return $r('app.media.ic_back');
    case 'next': return $r('app.media.ic_next');
    case 'download': return $r('app.media.ic_download');
    case 'cloud': return $r('app.media.ic_cloud');
    case 'check': return $r('app.media.ic_check');
    case 'scan': return $r('app.media.ic_scan');
    case 'search': return $r('app.media.ic_search');
    case 'more': return $r('app.media.ic_more');
    case 'plus': return $r('app.media.ic_plus');
    case 'refresh': return $r('app.media.ic_refresh');
    case 'edit': return $r('app.media.ic_edit');
    case 'account': return $r('app.media.ic_account');
    default: return $r('app.media.ic_link');
  }
}

@Component
export struct AppIcon {
  @Prop name: string = 'link';
  @Prop glyphSize: number = 22;
  @Prop tint: ResourceColor = $r('app.color.ds_text_primary');

  build() {
    Image(iconRes(this.name))
      .width(this.glyphSize)
      .height(this.glyphSize)
      .fillColor(this.tint)
      .objectFit(ImageFit.Contain)
      .draggable(false)
      .accessibilityLevel('no')
  }
}
