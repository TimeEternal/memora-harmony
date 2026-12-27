import { MemoryCard } from '../model/MemoraModels';

/**
 * Shared cover photo renderer resolving local sandbox photo -> AI remote photo -> bundled sample media.
 * Callers should guard with MemoryFormatters.hasCardPhoto(card) when providing a text-card fallback.
 */
@Component
export struct MemoryPhotoImage {
  @Prop card: MemoryCard;
  @Prop imgWidth: string | number = '100%';
  @Prop imgHeight: number = 160;
  @Prop imgRadius: number = 0;

  private resolvePhotoSource(): string | Resource {
    if (this.card.localImageUri.length > 0) {
      return this.card.localImageUri;
    }
    if (this.card.remoteImageUrl !== undefined && this.card.remoteImageUrl.length > 0) {
      return this.card.remoteImageUrl;
    }
    if (this.card.visualKind === 'photo_food') {
      return $r('app.media.sample_yakiniku');
    }
    return $r('app.media.sample_desk');
  }

  build() {
    Image(this.resolvePhotoSource())
      .width(this.imgWidth)
      .height(this.imgHeight)
      .borderRadius(this.imgRadius)
      .objectFit(ImageFit.Cover)
  }
}
