import 'search.dart' show stem;

/// Words that say little by themselves, and how people put a question.
const smallWords = {
  'the', 'a', 'an', 'and', 'or', 'but', 'of', 'to', 'in', 'on', 'at', 'by', 'for', 'from', 'with', 'as', 'is', 'are', 'was', 'were', 'be', 'been', 'am', 'it', 'its', 'this', 'that', 'these', 'those', 'there', 'then', 'than', 'so', 'if', //
  'he', 'him', 'his', 'she', 'her', 'they', 'them', 'their', 'we', 'us', 'our', 'you', 'your', 'i', 'me', 'my', 'do', 'does', 'did', 'has', 'have', 'had', 'will', 'would', 'shall', 'should', 'can', 'could', 'may', 'not', 'no', 'up', 'out', 'into', //
  'who', 'whom', 'which', 'what', 'where', 'when', 'why', 'how', 'about', 'thing', 'things', 'stuff', 'something', 'someone', 'verse', 'verses', 'scripture', 'scriptures', 'bible', 'passage', 'text', 'say', 'says', 'said', 'talk', 'talks', 'talking', 'mention', 'mentions', //
  'one', 'ones', 'like', 'find', 'show', 'get', 'got', 'goes', 'also', 'just', 'some', 'any', 'all', 'very', 'really', 'kind', 'without', 'dont', 'doesnt', 'didnt', 'isnt', 'arent', 'wasnt', 'cant', 'couldnt', 'wont', 'wouldnt', 'shouldnt', 'im', 'ill', 'youre', 'theyre', 'whats', 'wheres', 'whos', 'must', 'more', 'after', 'before', 'over', 'thou', 'thee', 'thy', 'thine', 'ye', 'unto', 'hath', 'doth', 'hast',
};

/// Forms that no rule finds.
final Map<String, String> irregular = {
  for (final l in _irregular.split(';'))
    if (l.trim().split(' ') case final w) for (final x in w) x: w.first,
};
const _irregular = 'child children;man men;woman women;foot feet;tooth teeth;ox oxen;wife wives;life lives;wolf wolves;knife knives;thief thieves;'
    'evening evenings;morning mornings;nothing;everything;anything;heaven heavens heavenly;during;offspring;willing willingly;'
    'give gave given gives giving giver;forgiv forgive forgives forgave forgiven forgiving forgiveness;take took taken takes taking;see saw seen sees seeing;speak spoke spoken speaks speaking;write wrote written writes writing;'
    'know knew known knows knowing;teach taught teaches teaching teacher teachers teachings;think thought thinks thinking thoughts;bring brought brings bringing;buy bought buys buying;seek sought seeks seeking;fight fought fights fighting;'
    'come came comes coming;go went gone goes going;eat ate eaten eats eating;drink drank drunk drinks drinking;fall fell fallen falls falling;rise rose risen rises rising arise arose arisen;choos choose chose chosen chooses choosing;break broke broken breaks breaking;'
    'sin sins sinned sinning sinner sinners sinful;die died dies dying dead death deaths;live lived living alive;begin began begun begins beginning beginnings;swear swore sworn swears;bear bore borne bears bearing;born birth;tear tore torn tears tearing;wear wore worn wears wearing;'
    'build built builds building buildings builder builders;send sent sends sending;keep kept keeps keeping;sleep slept sleeps sleeping asleep;weep wept weeps weeping;feel felt feels feeling;leave left leaves leaving;lose lost loses losing;find found finds finding;'
    'hold held holds holding;stand stood stands standing;run ran runs running runner;sing sang sung sings singing singer singers;sit sat sits sitting;throw threw thrown throws throwing;grow grew grown grows growing growth;shine shone shines shining;hide hid hidden hides hiding;'
    'pray prayed prays praying prayer prayers;serve served serves serving servant servants service;believ believe believes believed believing believer believers belief;wise wisely wisdom wiser wisest;strong strongly strength strengthen strengthened stronger;'
    'holy holiness;angry anger angrily;proud pride;true truth truly truthful;hungry hunger;thirsty thirst;heal healed heals healing;marry married marries marriage marriages;baptiz baptize baptized baptizes baptizing baptism baptise baptised;obey obeyed obeys obedient obedience obeying;'
    'peace peaceful peaceable peaceably;joy joyful joyfully;patient patience patiently;humble humbly humility;faithful faithfully faithfulness;righteous righteousness righteously;create created creates creation creator;save saved saves saving salvation savior saviour;'
    'resurrect resurrection resurrected;crucify crucified;prophesy prophecy prophecies prophesied prophesying prophet prophets prophetic;worship worshipped worshiped worshipping worshiping worshipper worshippers;repent repentance repentant repented repents;persecute persecution persecuted persecutors;'
    'tempt temptation tempted tempter temptations;comfort comforted comforts comforting comforter;endure endurance endured endures enduring;judg judge judges judged judging judgment judgments judgement judgements;rich riches;poor poverty;anxious anxiety anxieties anxiously;gentle gentleness gently;'
    'generous generosity generously;grateful gratitude;hospitable hospitality;preach preached preaches preaching preacher;encourag encourage encouraged encourages encouraging encouragement;disciplin discipline disciplined disciplines;circumcis circumcise circumcised circumcision';

/// Old words, or those of other translations, for what the text here says.
const _older = {
  'charity': 'love', 'lord': 'jehovah', 'ghost': 'spirit', 'hell': 'gehenna grave hades', 'sheol': 'grave', 'cross': 'stake', 'crucify': 'stake impale execute nail', 'church': 'congregation', 'grace': 'undeserved kindness', //
  'suffer': 'patient endure', 'verily': 'truly', 'behold': 'look', 'begat': 'father', 'begotten': 'only-begotten son', 'raiment': 'clothing garment', 'vanity': 'futility futile', 'iniquity': 'error sin lawless', 'transgression': 'transgress sin', 'covet': 'desire covetous', //
  'fornication': 'sexual immorality', 'adultery': 'adultery adulterer', 'lust': 'desire lustful', 'longsuffering': 'patient', 'meek': 'mild meekness', 'supplication': 'plead', 'tribulation': 'tribulation trial', 'gentile': 'nation', 'saint': 'holy', 'apostle': 'apostle', //
  'yahweh': 'jehovah', 'christ': 'jesus messiah', 'devil': 'satan', 'satan': 'devil', 'psalm': 'melody', 'manger': 'manger', 'whale': 'fish', 'ark': 'chest', 'armor': 'suit', 'armour': 'suit', 'chariot': 'chariot', 'wrath': 'anger rage', 'mansion': 'dwelling', 'comforter': 'helper', 'rapture': 'caught', //
  'tithe': 'tenth', 'communion': 'bread', 'conscience': 'conscience', 'bishop': 'overseer', 'deacon': 'ministerial', 'elder': 'elder overseer', 'pastor': 'shepherd', 'sabbath': 'sabbath', 'sinew': 'sinew', 'fruit': 'fruitage', 'want': 'lack need', 'tomorrow': 'next', 'renew': 'new', 'renewing': 'new', 'demon': 'spirit', 'demonic': 'spirit', 'kid': 'child', 'teenager': 'youth young', 'weep': 'tears', 'wept': 'tears', 'gift': 'present', 'cheerful': 'glad', 'boss': 'master', 'abortion': 'womb', 'homosexual': 'men', 'dragon': 'devil', 'overflow': 'well-filled full', 'runneth': 'well-filled', 'fowl': 'bird', //
};

/// The same said another way, and further off: each finds the others.
const _same = 'worry anxious;fear afraid;happy joy rejoice;angry wrath rage;faith believ;heal cure;snake serpent;idol image;enemy foe;kill murder slay;humble lowly;lazy sluggard;brave courage;flood deluge;miracle powerful;pretty beautiful;forgiv pardon;donkey ass;jail prison;doctor physician';
const _alike = 'worry concern trouble;afraid scared terrify frighten dread;happy glad cheerful delight;sad grief sorrow mourn grieve;fury furious rage;money silver riches wealth;company companion friend association associate;enemy adversary;husband wife marry;'
    'parent father mother;teen youth young;old aged;lie falsehood deceive;steal thief rob;drunkard wine;gossip slander;proud haughty arrogant;humble modest;bold courage;weak weakness;tired weary exhaust;sick ill disease;pain suffer agony;help assist aid;protect guard refuge shelter;'
    'wise understanding;foolish stupid fool;advice counsel;discipline reproof correct;law commandment;promise vow oath covenant;king ruler;work labor toil;trust confidence rely;mercy compassion pity;kindness goodness;patient endure;pray supplication beg plead;sing song;praise glorify;'
    'thankful thank grateful;dirty unclean;end conclusion;world earth;paradise garden;angel cherub seraph;evil wicked;storm wind;boat ship;road path way;house home;city town;dream vision;resurrect raise;jealous envy;hate hatred;fight quarrel strife war;alone lonely abandoned;'
    'depress crushed downhearted brokenhearted;sex immorality;magic sorcery spiritism;wedding marry bride;funeral bury burial;reward prize;test trial;faithful loyal;loyal devoted;honest truthful integrity;generous give;welcome hospitable;preach proclaim declare witness;teach instruct;remember memory;'
    'animal beast creature;lamb sheep;evil injurious';

final Map<String, List<(String, double)>> _kin = () {
  final out = <String, List<(String, double)>>{};
  void put(String a, String b, double sure) {
    final from = stem(a), to = stem(b);
    if (from != to) (out[from] ??= []).add((to, sure));
  }

  for (final e in _older.entries) {
    for (final w in e.value.split(RegExp('[ -]'))) {
      put(e.key, w, .75);
    }
  }
  for (final (groups, sure) in const [(_same, .75), (_alike, .45)]) {
    for (final l in groups.split(';')) {
      final all = l.split(' ');
      for (final a in all) {
        for (final b in all) {
          if (a != b) put(a, b, sure);
        }
      }
    }
  }
  return out;
}();

/// What [root], a word without its ending, is also said as, and how near it is.
List<(String, double)> kinOf(String root) => _kin[root] ?? const [];
