import 'package:anymex/widgets/common/cards/media_card_registry.dart';
import 'package:anymex/widgets/common/cards/styles/expressive_card.dart';
import 'package:anymex/widgets/common/cards/styles/frosted_card.dart';
import 'package:anymex/widgets/common/cards/styles/halo_card.dart';
import 'package:anymex/widgets/common/cards/styles/legacy_card.dart';
import 'package:anymex/widgets/common/cards/styles/notch_card.dart';
import 'package:anymex/widgets/common/cards/styles/segments_card.dart';
import 'package:anymex/widgets/common/cards/styles/ticket_card.dart';

export 'styles/expressive_card.dart';
export 'styles/frosted_card.dart';
export 'styles/halo_card.dart';
export 'styles/legacy_card.dart';
export 'styles/notch_card.dart';
export 'styles/segments_card.dart';
export 'styles/ticket_card.dart';

void registerBuiltInMediaCardStyles() {
  MediaCardRegistry.register(ExpressiveCardStyle());
  MediaCardRegistry.register(FrostedCardStyle());
  MediaCardRegistry.register(NotchCardStyle());
  MediaCardRegistry.register(HaloCardStyle());
  MediaCardRegistry.register(SegmentsCardStyle());
  MediaCardRegistry.register(TicketCardStyle());
  MediaCardRegistry.register(LegacyCardStyle());
}
