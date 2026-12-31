import 'scripture.dart';
import 'search.dart';

/// A story or subject people know by a name of its own, and where it is.
class Topic {
  Topic(this.name, this.also, this.at);
  final String name, also;
  final List<Cite> at;
}

/// What it's called; other words for it; where. For "the prodigal son", or a
/// phrase from another translation. Where things are only, no Bible text.
const _all = '''
The creation|six days God made everything heaven earth light|Ge 1:1-31
Adam and Eve in Eden|garden first man woman rib|Ge 2:7-25
The first sin|adam eve forbidden fruit serpent tree of knowledge fall of man disobey original sin|Ge 3:1-19
The first prophecy|seed offspring crush head serpent|Ge 3:15
Cain and Abel|first murder brother keeper offering|Ge 4:1-16
Noah's ark and the Flood|deluge animals two by two rain forty days|Ge 6:9-22; 7:1-24
The rainbow|covenant after the flood sign|Ge 9:8-17
The tower of Babel|languages confused|Ge 11:1-9
Abraham called to leave his home|abram ur haran covenant bless all nations|Ge 12:1-9
Sodom and Gomorrah|destroyed fire sulfur lot angels|Ge 19:1-29
Lot's wife|pillar of salt looked back|Ge 19:26; Lu 17:32
Abraham offers Isaac|sacrifice son ram moriah|Ge 22:1-18
Rebekah at the well|wife for isaac servant camels|Ge 24:10-27
Jacob and Esau|birthright stew sold blessing stolen|Ge 25:29-34; 27:1-40
Jacob's ladder|dream stairway angels bethel|Ge 28:10-19
Jacob wrestles an angel|israel name hip|Ge 32:24-32
Joseph sold by his brothers|coat robe pit egypt|Ge 37:3-36
Joseph and Potiphar's wife|temptation ran away garment|Ge 39:7-20
Joseph forgives his brothers|egypt food famine reunion|Ge 45:1-15; 50:15-21
Baby Moses in the basket|nile pharaoh's daughter ark papyrus|Ex 2:1-10
The burning bush|moses god's name i am|Ex 3:1-15
The ten plagues|egypt pharaoh frogs locusts blood firstborn|Ex 7:14-25; 12:29-32
The first Passover|lamb blood doorposts|Ex 12:1-28
The parting of the Red Sea|moses egyptians crossing dry ground|Ex 14:10-31
Manna|bread from heaven wilderness quail|Ex 16:4-36
The Ten Commandments|ten words law sinai tablets|Ex 20:1-17; De 5:6-21
The golden calf|aaron idol|Ex 32:1-35
Love your neighbor as yourself|second greatest commandment|Le 19:18; Mt 22:39
The bronze serpent|copper snake pole|Nu 21:4-9; Joh 3:14, 15
Balaam's donkey|ass spoke talking animal|Nu 22:21-35
Moses strikes the rock|water meribah|Nu 20:1-13
The greatest commandment|love god whole heart soul mind shema hear o israel|De 6:4, 5; Mt 22:36-40
Teach your children|parents family raise kids inculcate|De 6:6, 7; Pr 22:6; Eph 6:4
Choose life|blessing curse set before you|De 30:19, 20
Rahab hides the spies|jericho scarlet cord prostitute|Jos 2:1-21
The walls of Jericho|joshua march trumpets fell|Jos 6:1-20
The sun stands still|joshua long day|Jos 10:12-14
As for me and my house|serve jehovah lord household choose|Jos 24:15
Deborah and Barak|judge jael sisera tent pin|Jg 4:1-24
Gideon's 300 men|jars torches midian fleece|Jg 7:1-22
Jephthah's daughter|vow|Jg 11:30-40
Samson and Delilah|hair cut strength philistines|Jg 16:4-31
Ruth stays with Naomi|where you go i will go your people my people loyal|Ru 1:16, 17
Hannah's prayer|son samuel tabernacle eli|1Sa 1:9-28
Samuel called at night|speak servant is listening boy eli|1Sa 3:1-18
Man sees the outward appearance|god jehovah looks at the heart|1Sa 16:7
David and Goliath|giant sling stone shepherd philistine|1Sa 17:1-54
David and Jonathan|friendship friends|1Sa 18:1-4; 20:1-42
David and Bathsheba|adultery uriah nathan sin|2Sa 11:1-27; 12:1-14
Solomon's wisdom|two women one baby sword prostitutes|1Ki 3:5-28
Solomon's temple|built dedication|1Ki 6:1-38; 8:1-66
The queen of Sheba|visit solomon|1Ki 10:1-13
Elijah fed by ravens|widow zarephath flour oil|1Ki 17:1-16
Elijah and the prophets of Baal|mount carmel fire contest|1Ki 18:17-40
Elijah and the still small voice|calm low horeb cave discouraged|1Ki 19:9-18
Naboth's vineyard|ahab jezebel|1Ki 21:1-16
Elijah taken up in a chariot of fire|whirlwind windstorm elisha|2Ki 2:1-14
Naaman the leper healed|jordan seven times israelite girl elisha|2Ki 5:1-19
More with us than against us|elisha servant eyes opened horses fire|2Ki 6:15-17
Hezekiah and Sennacherib|185,000 assyrians angel jerusalem|2Ki 19:1-37
Josiah finds the book of the Law|young king|2Ki 22:1-20
The battle is not yours but God's|jehoshaphat stand still see salvation|2Ch 20:15-17
Nehemiah rebuilds the walls|jerusalem gates|Ne 2:11-20; 4:1-23
The joy of Jehovah is your stronghold|lord strength|Ne 8:10
Esther saves her people|for such a time as this mordecai haman queen|Es 4:13-16; 7:1-10
Job's trials|satan suffering lost everything integrity|Job 1:1-22; 2:1-10
Your word is a lamp to my foot|light path|Ps 119:105
The Lord is my shepherd|jehovah green pastures valley shadow cup overflows runneth|Ps 23:1-6
Be still and know that I am God|give in|Ps 46:10
Create in me a clean heart|pure david repentance|Ps 51:10
Cast your burden on Jehovah|throw lord sustain|Ps 55:22; 1Pe 5:7
God's name, Jehovah|personal name yahweh yhwh most high|Ps 83:18; Ex 3:15; Isa 42:8
Fearfully and wonderfully made|womb embryo formed|Ps 139:13-16
The meek will inherit the earth|live forever paradise earth righteous|Ps 37:10, 11, 29; Mt 5:5
Trust in the Lord with all your heart|jehovah lean own understanding paths straight|Pr 3:5, 6
The capable wife|virtuous woman good wife worth more than corals rubies|Pr 31:10-31
Pride goes before a fall|crash haughty|Pr 16:18
A soft answer turns away wrath|mild anger calm|Pr 15:1
Iron sharpens iron|friend|Pr 27:17
Go to the ant, you lazy one|sluggard work|Pr 6:6-11
A time for everything|season born die weep laugh dance|Ec 3:1-8
Two are better than one|threefold cord friend helps up|Ec 4:9-12
The dead know nothing|state of the dead soul where are the dead unconscious sleep|Ec 9:5, 10; Ps 146:4; Joh 11:11-14
Though your sins are as scarlet|white as snow forgive|Isa 1:18
Swords into plowshares|no more war peace nations|Isa 2:4; Mic 4:3
Born of a virgin|immanuel maiden prophecy|Isa 7:14; Mt 1:22, 23
Unto us a child is born|prince of peace wonderful counselor government|Isa 9:6, 7
The wolf and the lamb|lion paradise animals peace little boy lead|Isa 11:6-9; 65:25
They that wait upon the Lord|renew strength wings like eagles tired|Isa 40:28-31
Do not be afraid, I am with you|fear not courage strengthen right hand|Isa 41:10, 13
The suffering servant|messiah pierced lamb to the slaughter prophecy|Isa 53:1-12
No resident will say I am sick|sickness health blind see lame|Isa 33:24; 35:5, 6
New heavens and a new earth|build houses plant vineyards paradise|Isa 65:17-25; 2Pe 3:13; Re 21:1-5
Plans to prosper you|future and a hope thoughts of peace|Jer 29:11
The potter and the clay|mold|Jer 18:1-10
The new covenant|law in hearts|Jer 31:31-34; Lu 22:20
The valley of dry bones|ezekiel vision skeletons|Eze 37:1-14
Nebuchadnezzar's dream of a statue|image gold silver copper iron clay stone kingdom|Da 2:31-45
The fiery furnace|shadrach meshach abednego three hebrews gold image|Da 3:1-30
The writing on the wall|belshazzar hand mene tekel feast|Da 5:1-31
Daniel in the lions' den|darius prayer pit|Da 6:1-28
The seventy weeks|messiah 70 weeks prophecy|Da 9:24-27
Jonah and the whale|big fish nineveh|Jon 1:1-17; 2:1-10
What God requires of you|justice loyalty modest walk humbly|Mic 6:8
Test me with the tithe|tenth floodgates blessing|Mal 3:10
The birth of Jesus|christmas born bethlehem manger shepherds nativity mary joseph|Lu 2:1-20; Mt 1:18-25
The wise men|magi astrologers star gold frankincense myrrh herod|Mt 2:1-12
Jesus in the temple at twelve|boy teachers parents looking|Lu 2:41-52
The baptism of Jesus|john the baptist jordan dove spirit|Mt 3:13-17
The temptation of Jesus|devil wilderness stones into bread forty days|Mt 4:1-11
The Sermon on the Mount|jesus teaching mountain|Mt 5:1-48; 6:1-34; 7:1-29
The Beatitudes|happy blessed are the poor in spirit nine happinesses|Mt 5:3-12
Salt of the earth, light of the world|lamp shine|Mt 5:13-16
Turn the other cheek|slap eye for eye retaliate|Mt 5:38-42
Love your enemies|pray for those persecuting|Mt 5:43-48
The Lord's Prayer|our father hallowed be thy name model prayer kingdom come|Mt 6:9-13; Lu 11:2-4
Treasures in heaven|moth rust materialism|Mt 6:19-21
You cannot serve two masters|god and money mammon riches|Mt 6:24
Do not worry about tomorrow|anxious lilies of the field birds seek first the kingdom|Mt 6:25-34
Do not judge|judge not lest you be judged others straw rafter beam mote eye|Mt 7:1-5
The Golden Rule|do unto others as you would have them do treat|Mt 7:12; Lu 6:31
Ask, seek, knock|keep on asking given opened|Mt 7:7-11
The narrow gate|broad road destruction way to life|Mt 7:13, 14
The house on the rock|sand wise builder rain|Mt 7:24-27
Come to me and I will refresh you|weary loaded down rest yoke burden light|Mt 11:28-30
The parable of the sower|seed soil illustration|Mt 13:1-23
The wheat and the weeds|tares harvest|Mt 13:24-30, 36-43
The mustard seed|faith move mountains leaven|Mt 13:31, 32; 17:20
The pearl of high value|hidden treasure merchant great price|Mt 13:44-46
Jesus feeds five thousand|loaves two fish miracle multitude|Mt 14:13-21; Joh 6:1-14
Jesus walks on water|peter sinks boat sea storm|Mt 14:22-33
Jesus calms the storm|wind sea boat asleep|Mr 4:35-41
The transfiguration|moses elijah mountain shining|Mt 17:1-9
The keys of the kingdom|peter rock church congregation|Mt 16:13-19
Settling a problem with a brother|sins against you two witnesses go to him alone|Mt 18:15-17; 5:23, 24
How often to forgive|seventy seven times unmerciful slave debt|Mt 18:21-35
Marriage and divorce|what god has yoked together one flesh|Mt 19:3-9; Ge 2:24; Mal 2:16
Let the children come to me|young ones|Mr 10:13-16
The rich young ruler|camel eye of a needle|Mt 19:16-26
The workers in the vineyard|denarius last first|Mt 20:1-16
Jesus enters Jerusalem|palm branches colt donkey king triumphal entry|Mt 21:1-11
Jesus cleanses the temple|money changers cave of robbers overturned|Mt 21:12, 13; Joh 2:13-17
Pay Caesar's things to Caesar|taxes render|Mt 22:15-22
The sign of the last days|end times war famine earthquakes conclusion of the system signs|Mt 24:3-14; 2Ti 3:1-5; Lu 21:10, 11
Preach the good news in all the earth|gospel kingdom witnessing|Mt 24:14
The great tribulation|days cut short|Mt 24:21, 22; Re 7:14
The faithful and discreet slave|food at the proper time|Mt 24:45-47
The ten virgins|lamps oil foolish discreet bridegroom|Mt 25:1-13
The parable of the talents|money slaves buried|Mt 25:14-30
The sheep and the goats|judgment separate|Mt 25:31-46
The Last Supper|lord's evening meal memorial bread wine body blood communion|Mt 26:26-30; 1Co 11:23-26
Jesus prays in Gethsemane|garden let this cup pass sweat blood|Mt 26:36-46; Lu 22:39-46
Judas betrays Jesus|kiss thirty pieces of silver|Mt 26:14-16, 47-50
Peter denies Jesus|rooster crows cock three times|Mt 26:69-75
The death of Jesus|crucifixion golgotha impaled stake cross nailed good friday|Mt 27:32-56; Joh 19:17-37
The resurrection of Jesus|empty tomb easter third day angel mary magdalene|Mt 28:1-10; Joh 20:1-18
The Great Commission|make disciples all nations baptizing|Mt 28:19, 20
The good Samaritan|neighbor beaten robbers road jericho|Lu 10:25-37
Mary and Martha|busy sitting listening good portion|Lu 10:38-42
The rich man and Lazarus|abraham's bosom beggar|Lu 16:19-31
The prodigal son|lost son returned father fattened calf|Lu 15:11-32
The lost sheep and the lost coin|ninety nine|Lu 15:1-10
The rich fool|bigger storehouses barns greed|Lu 12:13-21
The ten lepers|one thanked grateful|Lu 17:11-19
The Pharisee and the tax collector|prayer humble temple|Lu 18:9-14
Zacchaeus in the tree|tax collector jericho climbed|Lu 19:1-10
The widow's two coins|mites small donation treasury|Lu 21:1-4; Mr 12:41-44
The criminal beside Jesus|thief on the cross with me in paradise|Lu 23:39-43
The road to Emmaus|two disciples walking resurrected|Lu 24:13-35
In the beginning was the Word|logos jesus prehuman|Joh 1:1-14
Water into wine|wedding cana first miracle|Joh 2:1-11
Born again|nicodemus water and spirit|Joh 3:1-8
For God so loved the world|only begotten son everlasting life|Joh 3:16
The woman at the well|samaritan living water sychar worship spirit and truth|Joh 4:4-26
The truth will set you free|know|Joh 8:32
The good shepherd|sheep know voice lays down life|Joh 10:1-16
Lazarus raised from the dead|mary martha jesus wept gave way to tears|Joh 11:1-44
Jesus washes his disciples' feet|humility basin towel|Joh 13:1-17
A new commandment, love one another|disciples known by love|Joh 13:34, 35
In my Father's house are many mansions|dwelling places prepare|Joh 14:1-3
I am the way, the truth and the life|nobody comes to the father|Joh 14:6
The Father is greater than I am|trinity jesus god equal subject|Joh 14:28; 1Co 11:3; 15:28; Col 1:15
The Comforter|helper holy spirit paraclete|Joh 14:16, 17, 26
The vine and the branches|bear fruit remain in union|Joh 15:1-8
No greater love|lay down life for friends|Joh 15:13
No part of the world|neutrality politics neutral|Joh 17:14-16; 18:36
Doubting Thomas|nail prints believe without seeing|Joh 20:24-29
Do you love me? Feed my sheep|peter fish shore|Joh 21:15-17
Jesus ascends to heaven|cloud witnesses most distant part of the earth|Ac 1:6-11
Pentecost|holy spirit tongues of fire languages 3000 baptized|Ac 2:1-41
Ananias and Sapphira|lied holy spirit field|Ac 5:1-11
We must obey God rather than men|ruler authority apostles sanhedrin|Ac 5:27-29
The stoning of Stephen|martyr|Ac 7:54-60
Philip and the Ethiopian eunuch|chariot isaiah baptized|Ac 8:26-39
The conversion of Saul|road to damascus paul blind light|Ac 9:1-19
Dorcas raised|tabitha garments widows|Ac 9:36-42
Cornelius the centurion|first gentile not partial peter sheet vision|Ac 10:1-48
Abstain from blood|blood transfusion circumcision apostles decision|Ac 15:28, 29; Ge 9:4; Le 17:14
Paul and Silas in prison|jailer earthquake philippi singing|Ac 16:22-34
The Beroeans|examined the scriptures daily noble minded|Ac 17:10, 11
Paul on Mars Hill|areopagus athens unknown god|Ac 17:16-34
Eutychus falls from the window|asleep paul talking|Ac 20:7-12
More happiness in giving|better to give than receive blessed|Ac 20:35
Paul's shipwreck at Malta|storm island viper snake|Ac 27:13-44; 28:1-6
The wages of sin is death|gift everlasting life|Ro 6:23
All have sinned|fall short glory of god|Ro 3:23; 5:12
Nothing can separate us from God's love|death nor life angels|Ro 8:35-39
All things work together for good|god works|Ro 8:28
Transformed by making your mind over|renewing of your mind be not conformed molded system of things|Ro 12:2
Do not repay evil for evil|vengeance is mine revenge conquer with good|Ro 12:17-21
Submit to the governing authorities|government superior laws taxes|Ro 13:1-7
Stumbling others|food conscience weak brother|Ro 14:13-21; 1Co 8:9-13
Whoever calls on Jehovah's name will be saved|lord|Ro 10:13; Joe 2:32
Bad company corrupts good character|bad associations spoil useful habits|1Co 15:33; Pr 13:20
The love chapter|love is patient and kind charity suffereth long|1Co 13:1-13
Love never fails|charity never faileth|1Co 13:8
Way out of temptation|not beyond what you can bear|1Co 10:13
The resurrection of the dead|hope dead will rise death swallowed sting|1Co 15:12-58; Joh 5:28, 29; Ac 24:15
Your body is a temple|flee sexual immorality|1Co 6:18-20
Homosexual acts|gay men who lie with men|Ro 1:26, 27; 1Co 6:9-11
Drunkenness|alcohol drunk wine|Pr 20:1; 23:29-35; Eph 5:18
Marry only in the Lord|christian believer|1Co 7:39
Unequally yoked|unbelievers light darkness|2Co 6:14-18
A thorn in the flesh|paul weakness my grace is sufficient|2Co 12:7-10
God loves a cheerful giver|donate|2Co 9:6, 7
The God of all comfort|tribulation trials|2Co 1:3, 4
The fruitage of the spirit|fruit of the spirit love joy peace patience kindness self-control|Ga 5:22, 23
The works of the flesh|loose conduct idolatry|Ga 5:19-21
You reap what you sow|god is not one to be mocked|Ga 6:7
Do not give up doing what is fine|tire out weary well doing|Ga 6:9
The armor of God|suit of armor shield helmet sword breastplate whole|Eph 6:10-18
Husbands and wives|family headship love your wife respect|Eph 5:21-33; Col 3:18, 19; 1Pe 3:1-7
Do not let the sun set on your anger|wrath angry|Eph 4:26, 27
No rotten word|corrupt communication swearing speech mouth|Eph 4:29
Children, obey your parents|honor father mother|Eph 6:1-3
Do not be anxious over anything|peace of god prayer supplication worry|Php 4:6, 7
Whatever things are true|think on these things chaste lovable|Php 4:8
I can do all things through Christ|strength power|Php 4:13
Jesus' humility|emptied himself slave's form every knee bend|Php 2:5-11
Pray constantly|without ceasing always|1Th 5:17
Caught up in the clouds|rapture meet the lord in the air|1Th 4:13-18
If anyone does not want to work|neither let him eat lazy|2Th 3:10
The man of lawlessness|apostasy antichrist|2Th 2:1-12; 1Jo 2:18
Qualifications for elders|overseers bishops ministerial servants deacons|1Ti 3:1-13; Tit 1:5-9
The love of money|root of all evil riches content|1Ti 6:6-10
All Scripture is inspired of God|beneficial teaching reproving bible|2Ti 3:16, 17
Not forsaking our meeting together|assembling church attendance congregation|Heb 10:24, 25
The faith chapter|assured expectation of what is hoped for definition examples of faith|Heb 11:1-40
The word of God is alive|sharper than two-edged sword|Heb 4:12
Let marriage be honorable|marriage bed undefiled|Heb 13:4
Faith without works is dead|james|Jas 2:14-26
The tongue is a fire|bridle speech tame|Jas 3:2-12
Confess your sins|call the elders sick pray|Jas 5:13-16
Draw close to God|nigh oppose the devil|Jas 4:7, 8
The devil is like a roaring lion|devour adversary|1Pe 5:8
Always ready to make a defense|answer hope mildness|1Pe 3:15
A thousand years as one day|jehovah's patience|2Pe 3:8, 9
God is love|does not love has not known god|1Jo 4:8
Do not love the world|desire of the eyes|1Jo 2:15-17
Test the spirits|inspired statements|1Jo 4:1
Where Satan came from|lucifer war in heaven hurled down fallen angels demons|Re 12:7-12; Joh 8:44; Job 1:6
The four horsemen of the Apocalypse|white red black pale horse riders|Re 6:1-8
The 144,000|sealed heaven anointed little flock|Re 7:4-8; 14:1-5
The great crowd|multitude tribulation palm branches white robes|Re 7:9-17
The mark of the beast|666 number wild beast|Re 13:16-18
Babylon the Great|harlot prostitute false religion|Re 17:1-6; 18:1-8
Armageddon|har-magedon war of god almighty final battle|Re 16:14-16
The thousand years|millennium satan bound abyss|Re 20:1-6
The lake of fire|second death hell|Re 20:14, 15; 21:8
God will wipe out every tear|no more death pain mourning crying|Re 21:3, 4
Hell and Gehenna|hades sheol eternal torment grave|Ec 9:10; Mt 10:28; Ac 2:31
The soul|soul dies immortal|Eze 18:4; Ge 2:7
Images in worship|idols statues graven|Ex 20:4, 5; 1Jo 5:21
Spiritism|magic fortune telling witchcraft ouija horoscope astrology|De 18:10-12; Ga 5:20
Depression and discouragement|sad brokenhearted crushed in spirit loneliness suicidal|Ps 34:18; 1Pe 5:7; Ps 94:19
Grief when someone dies|comfort mourning funeral loss of loved one|Joh 11:32-36; 2Co 1:3, 4; Re 21:4
Friendship|choosing friends true friend|Pr 17:17; 18:24; 13:20
Gossip and slander|talebearer secrets|Pr 11:13; 16:28; 20:19
Sacrifice for sins, the ransom|jesus died for us|Mt 20:28; 1Ti 2:5, 6; Ro 5:8
''';

final Index<Topic> topics = Index(
  [for (final l in _all.trim().split('\n')) if (l.split('|') case [final name, final also, final at]) Topic(name, also, citesIn(at))],
  (t) => [(t.name, 1.4), (t.also, .8)],
);

/// Those [typed] is surely about, a few at most.
List<Hit<Topic>> topicsFor(String typed) {
  final small = wordsIn(typed).length;
  if (small == 0 || typed.trim().length < 4) return const [];
  final got = topics.find(typed).where((h) => h.all).toList();
  return got.where((h) => h.score > got.first.score * .6).take(small == 1 ? 2 : 3).toList();
}
