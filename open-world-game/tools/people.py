"""The other people in the game, for  tools/build_hero.py --person NAME.  Each becomes characters/people/NAME.glb: about 4000
triangles, two surfaces and one picture. All are grown up."""
M = lambda c, a, f, age="young", weight="averageweight", muscle="averagemuscle": {
    f"macrodetails/caucasian-male-{age}": c, f"macrodetails/asian-male-{age}": a, f"macrodetails/african-male-{age}": f,
    f"macrodetails/universal-male-{age}-{muscle}-{weight}": 1., f"macrodetails/proportions/male-{age}-averagemuscle-averageweight-idealproportions": .5}
W = lambda c, a, f, age="young", weight="averageweight": {
    f"macrodetails/caucasian-female-{age}": c, f"macrodetails/asian-female-{age}": a, f"macrodetails/african-female-{age}": f,
    f"macrodetails/universal-female-{age}-averagemuscle-{weight}": 1., f"macrodetails/proportions/female-{age}-averagemuscle-averageweight-idealproportions": .5}
# How much darker the photographed skin gets, which was lit brightly.
TAN = {"arjun": (.68, .52, .41), "meera": (.72, .56, .45), "david": (.85, .8, .78), "carlos": (.8, .69, .6), "sofia": (.84, .72, .64), "grace": (.85, .8, .78), "bandit": (.66, .52, .42), "soldier": (.66, .5, .4), "police": (.72, .56, .45)}
# shape, skin, outfit, shoes, hair, colour of the hair, colours that the outfit is multiplied with
PEOPLE = {
    "arjun": (M(.5, .2, .3), "young_asian_male", "male_casualsuit01", "shoes01", "hair_short01", (.09, .07, .06), (1, 1, 1)),
    "david": (M(.1, 0., .9), "young_african_male", "male_casualsuit03", "shoes04", "hair_afro01", (.08, .07, .07), (1, 1, 1)),
    "carlos": (M(.9, .1, 0., weight="maxweight"), "middleage_caucasian_male", "male_elegantsuit01", "shoes02", "hair_short02", (.35, .33, .31), (1, 1, 1)),
    "meera": (W(.5, .2, .3), "young_asian_female", "female_casualsuit01", "shoes01", "hair_ponytail01", (.09, .06, .05), (1, 1, 1)),
    "sofia": (W(1., 0., 0.), "young_caucasian_female", "female_casualsuit02", "shoes04", "hair_long01", (.34, .19, .1), (1, 1, 1)),
    "grace": (W(.1, 0., .9), "middleage_african_female", "female_elegantsuit01", "shoes02", "hair_bob01", (.07, .06, .06), (1, 1, 1)),
    "bandit": (M(.6, .2, .2, muscle="maxmuscle"), "middleage_caucasian_male", "male_casualsuit04", "shoes03", "hat_fedora01", (.3, .24, .16), "khaki"),
    "soldier": (M(.5, .2, .3, muscle="maxmuscle"), "young_asian_male", "male_worksuit01", "shoes03", "hair_short04", (.06, .05, .05), "camouflage"),
    "police": (M(.6, .3, .1, muscle="maxmuscle"), "middleage_caucasian_male", "male_worksuit01", "shoes02", "hair_short01", (.06, .05, .05), "navy"),
}
