import 'prompt.dart';

/// The built-in prompts, in the order the sheet lists them (m4-design §4.1).
/// Ids are stable, so a title or text can be reworded later.
const builtInPrompts = [
  Prompt(
    id: 'builtin:critique',
    title: 'Critique my painting',
    text:
        "This is a photo of my oil painting in progress. Give me an honest "
        "critique: what's working, what isn't, and the two or three changes "
        'that would improve it most.',
    builtIn: true,
  ),
  Prompt(
    id: 'builtin:values',
    title: 'Check values',
    text:
        'Compare the values (lights and darks) in my painting with the '
        'reference. Where are they off, and which areas should I make '
        'lighter or darker?',
    builtIn: true,
    comparesWithReference: true,
  ),
  Prompt(
    id: 'builtin:drawing',
    title: 'Check drawing',
    text:
        'Compare the drawing and proportions in my painting with the '
        'reference. Point out shapes, angles, or placements that are off, '
        'and say where.',
    builtIn: true,
    comparesWithReference: true,
  ),
  Prompt(
    id: 'builtin:color',
    title: 'Check color',
    text:
        'Compare the colors in my painting with the reference. Which areas '
        'are off in hue, saturation, or temperature, and how would you mix '
        'them closer in oils?',
    builtIn: true,
    comparesWithReference: true,
  ),
  Prompt(
    id: 'builtin:next',
    title: 'What next?',
    text:
        "I'm partway through this painting. What should I work on next, and "
        'in what order?',
    builtIn: true,
  ),
  Prompt(
    id: 'builtin:finishing',
    title: 'Finishing touches',
    text:
        'I think this painting is nearly done. What finishing touches would '
        'you suggest, and is there anything I should leave alone?',
    builtIn: true,
  ),
];
