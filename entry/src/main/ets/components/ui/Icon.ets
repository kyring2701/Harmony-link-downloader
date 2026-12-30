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
    // Selected navigation glyphs carry the brand stroke directly so outline
    // quality is preserved (Image.fillColor would fill open paths).
    case 'download_active': return $r('app.media.ic_download_active');
    case 'tasks_active': return $r('app.media.ic_tasks_active');
    case 'files_active': return $r('app.media.ic_files_active');
    case 'user_active': return $r('app.media.ic_user_active');
    // Accent variants for the active bottom navigation glyphs.
    case 'download_active_lake': return $r('app.media.ic_download_active_lake');
    case 'tasks_active_lake': return $r('app.media.ic_tasks_active_lake');
    case 'files_active_lake': return $r('app.media.ic_files_active_lake');
    case 'user_active_lake': return $r('app.media.ic_user_active_lake');
    case 'download_active_teal': return $r('app.media.ic_download_active_teal');
    case 'tasks_active_teal': return $r('app.media.ic_tasks_active_teal');
    case 'files_active_teal': return $r('app.media.ic_files_active_teal');
    case 'user_active_teal': return $r('app.media.ic_user_active_teal');
    case 'download_active_mint': return $r('app.media.ic_download_active_mint');
    case 'tasks_active_mint': return $r('app.media.ic_tasks_active_mint');
    case 'files_active_mint': return $r('app.media.ic_files_active_mint');
    case 'user_active_mint': return $r('app.media.ic_user_active_mint');
    case 'download_active_aurora': return $r('app.media.ic_download_active_aurora');
    case 'tasks_active_aurora': return $r('app.media.ic_tasks_active_aurora');
    case 'files_active_aurora': return $r('app.media.ic_files_active_aurora');
    case 'user_active_aurora': return $r('app.media.ic_user_active_aurora');
    case 'download_active_sakura': return $r('app.media.ic_download_active_sakura');
    case 'tasks_active_sakura': return $r('app.media.ic_tasks_active_sakura');
    case 'files_active_sakura': return $r('app.media.ic_files_active_sakura');
    case 'user_active_sakura': return $r('app.media.ic_user_active_sakura');
    case 'download_active_sunset': return $r('app.media.ic_download_active_sunset');
    case 'tasks_active_sunset': return $r('app.media.ic_tasks_active_sunset');
    case 'files_active_sunset': return $r('app.media.ic_files_active_sunset');
    case 'user_active_sunset': return $r('app.media.ic_user_active_sunset');
    case 'download_active_graphite': return $r('app.media.ic_download_active_graphite');
    case 'tasks_active_graphite': return $r('app.media.ic_tasks_active_graphite');
    case 'files_active_graphite': return $r('app.media.ic_files_active_graphite');
    case 'user_active_graphite': return $r('app.media.ic_user_active_graphite');
    // Semantic aliases used by older business pages. Keeping them here avoids a
    // fallback to the generic link glyph when a page asks for a related concept.
    case 'folder':
    case 'document': return $r('app.media.ic_files');
    case 'wifi': return $r('app.media.ic_network');
    case 'spark': return $r('app.media.ic_appearance');
    case 'info': return $r('app.media.ic_help');
    case 'clock': return $r('app.media.ic_history');
    case 'entries':
    case 'collection': return $r('app.media.ic_tasks');
    case 'comment': return $r('app.media.ic_edit');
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
      .objectFit(ImageFit.Contain)
      .draggable(false)
      .accessibilityLevel('no')
  }
}
