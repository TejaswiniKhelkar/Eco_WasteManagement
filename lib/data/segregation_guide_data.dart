import '../models/segregation_guide.dart';

/// Maintainable local dataset for EcoCycle's waste segregation & recycling guides.
abstract final class SegregationGuideData {
  static const List<SegregationGuideItem> items = <SegregationGuideItem>[
    SegregationGuideItem(
      category: SegregationCategory.wetWaste,
      tagline: 'Daily biodegradable kitchen scraps and food leftovers.',
      examples: [
        'Fruit & vegetable peels',
        'Cooked food leftovers',
        'Tea leaves & coffee grounds',
        'Crushed eggshells',
        'Spoiled dairy or bread',
      ],
      disposalMethod:
          'Drain excess liquid and place wet waste in a covered, ventilated green bin lined with a compostable bag or newspaper.',
      disposalSteps: [
        'Strain soups, oils, and excess moisture before discarding scraps.',
        'Remove plastic stickers, rubber bands, or foil wrappers from produce.',
        'Collect items in a dedicated green kitchen caddy with a snug lid.',
        'Empty daily into your household compost bin or wet-waste collection bin.',
      ],
      recyclingPossibilities:
          'Wet waste is not processed in dry recycling facilities, but can be converted into nutrient-rich compost or biogas through aerobic composting and anaerobic digestion.',
      isRecyclable: false,
      compostingGuidance:
          'Layer wet kitchen scraps with dry carbon materials like shredded cardboard or dry leaves (roughly 1:2 ratio) and turn weekly to keep odors low.',
      safetyPrecautions: [
        'Keep the bin lid closed to prevent flies and rodent attraction.',
        'Do not mix broken glass, diapers, or sanitary waste with wet waste.',
        'Wash hands and rinse the wet caddy regularly with mild soap.',
      ],
    ),
    SegregationGuideItem(
      category: SegregationCategory.dryWaste,
      tagline: 'Clean, non-biodegradable materials sorted for recovery.',
      examples: [
        'Cardboard boxes & newspapers',
        'Clean glass jars & bottles',
        'Aluminum & tin food cans',
        'Dry paper cartons',
        'Clean textile scraps',
      ],
      disposalMethod:
          'Ensure items are dry and free of food residue, flatten bulky cardboard, and place loosely inside the blue dry-waste bin.',
      disposalSteps: [
        'Empty and lightly rinse jars, tins, and cartons, then let them air dry.',
        'Flatten cardboard boxes and paperboard sleeves to save bin space.',
        'Keep paper separate from leaky containers so fibers stay clean.',
        'Place items loosely in the blue bin rather than tying them inside dark bags.',
      ],
      recyclingPossibilities:
          'Clean paper, corrugated cardboard, aluminum cans, steel tins, and intact glass bottles have high material recovery rates when kept dry and uncontaminated.',
      isRecyclable: true,
      safetyPrecautions: [
        'Wrap chipped or broken glass in thick newspaper and label it clearly before disposal.',
        'Watch for sharp edges on opened metal lids and food cans.',
        'Keep greasy pizza boxes and soaked tissues out of clean paper stacks.',
      ],
    ),
    SegregationGuideItem(
      category: SegregationCategory.plasticWaste,
      tagline: 'Rigid bottles, containers, and clean packaging plastics.',
      examples: [
        'PET water & beverage bottles',
        'HDPE milk & detergent jugs',
        'Clean food tubs & takeaway lids',
        'Shampoo & personal-care bottles',
        'Clean bubble wrap & polythene',
      ],
      disposalMethod:
          'Rinse out food or soap residue, crush bottles to reduce volume, and sort clean rigid plastics into the blue recyclables stream.',
      disposalSteps: [
        'Empty liquids completely and give containers a quick rinse.',
        'Air dry containers and flatten bottles with caps secured if accepted locally.',
        'Check the resin code (1–7) and keep clean rigid plastics separate from soiled films.',
        'Deposit sorted plastics in the dry recyclables bin or neighborhood collection drop.',
      ],
      recyclingPossibilities:
          'PET (#1) and HDPE (#2) bottles are widely recycled into fibers, crates, and new packaging; clean flexible wraps may require dedicated store drop-off bins.',
      isRecyclable: true,
      safetyPrecautions: [
        'Never burn plastic waste, as it releases toxic fumes and micro-particulates.',
        'Do not reuse chemical or pesticide plastic containers for storing food or water.',
        'Keep plastic bags away from small children and animals.',
      ],
    ),
    SegregationGuideItem(
      category: SegregationCategory.eWaste,
      tagline: 'Discarded electronics, cables, batteries, and small appliances.',
      examples: [
        'Old smartphones & feature phones',
        'Laptops, keyboards & routers',
        'Power banks & lithium batteries',
        'Chargers, HDMI & USB cables',
        'Broken kettles & LED bulbs',
      ],
      disposalMethod:
          'Store discarded electronics separately in a dry box and hand them over exclusively at certified e-waste collection kiosks or authorized take-back centers.',
      disposalSteps: [
        'Back up and factory-reset phones, tablets, or laptops before disposal.',
        'Remove loose batteries if detachable and tape battery terminals.',
        'Coil cables and store damaged or swollen batteries in a cool, dry non-metal container.',
        'Deliver items to an authorized e-waste drop-off point—never place them in regular bins.',
      ],
      recyclingPossibilities:
          'Certified recyclers safely recover valuable copper, aluminum, gold, and rare metals from circuit boards while isolating lead and mercury.',
      isRecyclable: true,
      safetyPrecautions: [
        'Never puncture, crush, or incinerate lithium-ion batteries or power banks.',
        'Do not discard e-waste in household trash where compactor trucks can trigger battery fires.',
        'Handle cracked screens and fluorescent/CFL bulbs carefully to avoid cuts or mercury exposure.',
      ],
    ),
    SegregationGuideItem(
      category: SegregationCategory.hazardousWaste,
      tagline: 'Toxic, flammable, corrosive, or bio-hazardous household items.',
      examples: [
        'Expired medicines & syringes',
        'Paint cans, thinners & solvents',
        'Pesticides & garden chemicals',
        'Bleach, drain cleaners & aerosols',
        'Used motor oil & automotive fluids',
      ],
      disposalMethod:
          'Keep hazardous products in their original sealed containers and take them to a designated household hazardous waste collection facility.',
      disposalSteps: [
        'Keep chemicals in their original labeled bottles so handlers know the contents.',
        'Tighten caps securely and place containers upright inside a leak-proof tray.',
        'Place sharp medical items inside a puncture-proof, sealed sharps container.',
        'Bring sealed items to a pharmacy take-back box or hazardous waste drop-off event.',
      ],
      recyclingPossibilities:
          'Certain items like motor oil, car batteries, and latex paint can be re-refined or safely neutralized at specialized hazardous waste facilities.',
      isRecyclable: false,
      safetyPrecautions: [
        'Never pour solvents, paints, or medicines down sinks, toilets, or storm drains.',
        'Never mix different household chemicals (such as bleach and ammonia), which can release toxic gas.',
        'Store away from heat sources, children, and pets until drop-off.',
      ],
    ),
    SegregationGuideItem(
      category: SegregationCategory.organicWaste,
      tagline: 'Garden trimmings, yard debris, and untreated plant matter.',
      examples: [
        'Fallen dry leaves & grass clippings',
        'Small pruned twigs & branches',
        'Wilted flowers & plant trimmings',
        'Coconut husks & untreated wood shavings',
        'Raw fruit & vegetable yard compostables',
      ],
      disposalMethod:
          'Separate garden and plant matter from plastics or stones and place in a dedicated organic/compost bin or home compost pile.',
      disposalSteps: [
        'Remove plant pots, plastic plant tags, twist ties, and stones.',
        'Chop thick stems or branches into small pieces to speed decomposition.',
        'Keep dry leaves and twigs in a breathable sack to balance moist kitchen waste.',
        'Feed into a home compost tumbler or place in the green organic collection bin.',
      ],
      recyclingPossibilities:
          'Yard and garden organics are 100% recoverable into mulch, wood chips, and soil-enriching compost when kept free of synthetic litter.',
      isRecyclable: true,
      compostingGuidance:
          'Shred dry leaves and small twigs as "brown" carbon bulk; combine with moist green clippings or kitchen scraps and keep the pile damp like a wrung-out sponge.',
      safetyPrecautions: [
        'Avoid adding diseased plants or invasive weeds with mature seeds to cold home compost.',
        'Wear gardening gloves when handling thorny branches or decomposing yard piles.',
        'Keep compost bins away from open flames and never burn dry garden leaves.',
      ],
    ),
  ];
}
