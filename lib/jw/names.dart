/// What publications are called, their kind and year; a plus: jw.org has it as
/// readable text. Names only, from the public catalogue (docs/READER.md).
/// k book, r brochure, t tract, d daily text, y yearbook, s series on jw.org,
/// p programme, b Bible, o other.
const catalogue = r'''
CA-brpgm17|p|2017|2016-2017 Circuit Assembly Program
CA-brpgm18|p|2018|2017-2018 Circuit Assembly Program—With Branch Representative
CA-brpgm19|p|2019|2018-2019 Circuit Assembly Program—With Branch Representative
CA-brpgm20|p|2020|2019-2020 Circuit Assembly Program—With Branch Representative
CA-brpgm21|p|2021|2020-2021 Circuit Assembly Program—With Branch Representative
CA-brpgm22|p|2022|2021-2022 Circuit Assembly Program With Branch Representative
CA-brpgm23|p|2023|2022-2023 Circuit Assembly Program With Branch Representative
CA-brpgm24|p|2024|2023-2024 Circuit Assembly Program With Branch Representative
CA-brpgm25|p|2025|2024-2025 Circuit Assembly Program With Branch Representative
CA-brpgm26|p|2026|2025-2026 Circuit Assembly Program With Branch Representative
CA-brpgm27|p|2027|2026-2027 Circuit Assembly Program With Branch Representative
CA-copgm17|p|2017|2016-2017 Circuit Assembly Program
CA-copgm18|p|2018|2017-2018 Circuit Assembly Program—With Circuit Overseer
CA-copgm19|p|2019|2018-2019 Circuit Assembly Program—With Circuit Overseer
CA-copgm20|p|2020|2019-2020 Circuit Assembly Program—With Circuit Overseer
CA-copgm21|p|2021|2020-2021 Circuit Assembly Program—With Circuit Overseer
CA-copgm22|p|2022|2021-2022 Circuit Assembly Program With Circuit Overseer
CA-copgm23|p|2023|2022-2023 Circuit Assembly Program With Circuit Overseer
CA-copgm24|p|2024|2023-2024 Circuit Assembly Program With Circuit Overseer
CA-copgm25|p|2025|2024-2025 Circuit Assembly Program With Circuit Overseer
CA-copgm26|p|2026|2025-2026 Circuit Assembly Program With Circuit Overseer
CA-copgm27|p|2027|2026-2027 Circuit Assembly Program With Circuit Overseer
CO-inv26|t|2026|2026 Convention Invitation
CO-pgm17|p|2017|2017 Regional Convention Program
CO-pgm18|p+|2018|2018 Regional Convention Program
CO-pgm19|p+|2019|2019 Regional Convention Program
CO-pgm20|p+|2020|2020 Regional Convention Program
CO-pgm21|p+|2021|2021 Regional Convention Program
CO-pgm22|p+|2022|2022 Convention Program
CO-pgm23|p|2023|2023 Convention Program
CO-pgm24|p|2024|2024 Convention Program
CO-pgm25|p|2025|2025 Convention Program
CO-pgm26|p|2026|2026 Convention Program
Lmn|r|1986|“Look! I Am Making All Things New”
Rbi8|b+|1984|New World Translation of the Holy Scriptures—With References
S-38|o|2026|Instructions for Our Christian Life and Ministry Meeting
S-478|o|2026|Considering God’s Word Is Truth—A Handbook to the Bible During the Congregation Bible Study
Ssb|k|1984|Sing Praises to Jehovah
T-13|t|1987|Why You Can Trust the Bible
T-14|t|1987|What Do Jehovah’s Witnesses Believe?
T-15|t|1994|Life in a Peaceful New World
T-16|t|1987|What Hope for Dead Loved Ones?
T-17|t|1992|A Peaceful New World—Will It Come?
T-18|t|1992|Jehovah’s Witnesses—What Do They Believe?
T-19|t|2005|Will This World Survive?
T-20|t|2000|Comfort for the Depressed
T-21|t|1998|Enjoy Family Life
T-22|t|1992|Who Really Rules the World?
T-23|t|2001|Jehovah—Who Is He?
T-24|t|1999|Jesus Christ—Who Is He?
T-25|t|2001|Do You Have an Immortal Spirit?
T-26|t|2001|Would You Like to Know More About the Bible?
T-27|t|2005|All Suffering Soon to End!
T-30|t+|2013|How Do You View the Bible?
T-31|t+|2013|How Do You View the Future?
T-32|t+|2013|What Is the Key to Happy Family Life?
T-33|t+|2013|Who Really Controls the World?
T-34|t+|2013|Will Suffering Ever End?
T-35|t+|2013|Can the Dead Really Live Again?
T-36|t+|2014|What Is the Kingdom of God?
T-37|t+|2014|Where Can We Find Answers to Life’s Big Questions?
T-73|t|2001|Who Are Jehovah’s Witnesses?
T-74|t|2001|Hellfire—Is It Part of Divine Justice?
T-82|t+|2007|You Can Trust the Creator
T-dth|t+|2025|Will You Ever See Your Loved Ones Who Have Died?
T-fam|t+|2025|How Can You Have a Happy Family?
T-ftr|t+|2025|Can We Enjoy Life Forever?
T-god|t+|2025|Who Is the True God?
T-jss|t+|2025|Does Jesus’ Advice Work Today?
T-kng|t+|2025|How Will God’s Kingdom Solve Our Problems?
T-pry|t+|2025|Is Anyone Listening to Our Prayers?
T-rlg|t+|2025|Do All Religions Please God?
T-sfr|t+|2025|Is Living Without Pain or Sadness Possible?
ad|k|1971|Aid to Bible Understanding
ba|r|1997|A Book for All People
be|k+|2002|Benefit From Theocratic Ministry School Education
bh|k+|2014|What Does the Bible Really Teach?
bhs|k+|2015|What Can the Bible Teach Us?
bi10|b|1611|King James Version
bi22|b|1901|American Standard Version
bm|r+|2009|The Bible—What Is Its Message?
bp|r|1993|The Government That Will Bring Paradise
bq|r|1977|Jehovah’s Witnesses and the Question of Blood
br78|r|1989|Jehovah’s Witnesses in the Twentieth Century
br84|r|1984|Centennial
brfi|r|2023|Purple Triangles—“Forgotten Victims” of the Nazi Regime
bt|k+|2022|“Bearing Thorough Witness” About God’s Kingdom
bw|k|1979|Choosing the Best Way of Life
by|b|1972|The Bible in Living English
ce|k|1985|Life—How Did It Get Here? By Evolution or by Creation?
cf|k+|2022|“Come Be My Follower”
cl|k+|2022|Draw Close to Jehovah
ct|k|1998|Is There a Creator Who Cares About You?
dg|r|2001|Does God Really Care About Us?
dn|r|1972|Divine Rulership—The Only Hope of All Mankind
dp|k|1999|Pay Attention to Daniel’s Prophecy!
dt|r|1980|The Path of Divine Truth Leading to Liberation
dy|r|1973|Divine Victory—Its Meaning for Distressed Humanity
ed|r+|2015|Jehovah’s Witnesses and Education
es17|d+|2016|Examining the Scriptures Daily—2017
es18|d+|2017|Examining the Scriptures Daily—2018
es19|d+|2018|Examining the Scriptures Daily—2019
es20|d+|2019|Examining the Scriptures Daily—2020
es21|d+|2020|Examining the Scriptures Daily—2021
es22|d+|2021|Examining the Scriptures Daily—2022
es23|d+|2022|Examining the Scriptures Daily—2023
es24|d+|2023|Examining the Scriptures Daily—2024
es25|d+|2024|Examining the Scriptures Daily—2025
es26|d+|2025|Examining the Scriptures Daily—2026
es27|d+|2026|Examining the Scriptures Daily—2027
fg|r+|2012|Good News From God!
fl|k|1978|Making Your Family Life Happy
foa|s|2024|From Our Archives
fu|r|1975|A Secure Future—How You Can Find It
fy|k+|1996|The Secret of Family Happiness
gc|r|1975|Is There a God Who Cares?
gf|r+|2000|You Can Be God’s Friend!
gh|k|1976|Good News—To Make You Happy
gl|r|2003|“See the Good Land”
gm|k|1989|The Bible—God’s Word or Man’s?
gnjvrg|o|2026|The Good News According to Jesus—Video Reference Guide
go|k|1977|Our Incoming World Government—God’s Kingdom
gt|k+|1991|The Greatest Man Who Ever Lived
gwt|k+|2026|God’s Word Is Truth—A Handbook to the Bible
hb|r|1990|How Can Blood Save Your Life?
hdu|s|2026|How Your Donations Are Used
hf|r+|2014|Your Family Can Be Happy
hl|r+|2013|How Can You Have a Happy Life?
hp|k|1980|Happiness—How to Find It
hs|k|1976|Holy Spirit—The Force Behind the Coming New Order!
hu|r|1974|Human Plans Failing as God’s Purpose Succeeds
ia|k+|2013|Imitate Their Faith
ie|r|1998|What Happens to Us When We Die?
ijwbq|s|2023|Bible Questions Answered
ijwbv|s|2024|Bible Verses Explained
ijwcl|s|2025|The Bible Changes Lives
ijwex|s|2026|Experiences of Jehovah’s Witnesses
ijwfq|s|2026|Frequently Asked Questions About Jehovah’s Witnesses
ijwhf|s|2027|Help for the Family
ijwia|s|2020|Imitate Their Faith
ijwif|s|2026|Imprisoned for Their Faith
ijwis|s|2017|Illustrated Bible Stories
ijwpkat|s|2027|Become Jehovah’s Friend—Activities
ijwwd|s|2026|Was It Designed?
ijwyp|s|2024|Young People Ask
int|b|1985|The Kingdom Interlinear Translation of the Greek Scriptures
ip-1|k|2000|Isaiah’s Prophecy—Light for All Mankind I
ip-2|k|2001|Isaiah’s Prophecy—Light for All Mankind II
it|k|2018|Insight on the Scriptures
jd|k+|2006|Live With Jehovah’s Day in Mind
je|r|1986|Jehovah’s Witnesses—Unitedly Doing God’s Will Worldwide
jl|r+|2014|Who Are Doing Jehovah’s Will Today?
jr|k+|2010|God’s Word for Us Through Jeremiah
jt|r|2000|Jehovah’s Witnesses—Who Are They? What Do They Believe?
jv|k|1993|Jehovah’s Witnesses—Proclaimers of God’s Kingdom
jy|k+|2015|Jesus—The Way, the Truth, the Life
ka|k|1973|God’s Kingdom of a Thousand Years Has Approached
kc|k|1981|“Let Your Kingdom Come”
kj|k|1971|“The Nations Shall Know That I Am Jehovah”—How?
kl|k|1995|Knowledge That Leads to Everlasting Life
km|o|2015|Kingdom Ministry
kn16|t|1973|Is Time Running Out for Mankind?
kn17|t|1973|Has Religion Betrayed God and Man?
kn18|t|1974|Government by God, Are You for It?—Or Against It?
kn19|t|1974|Is This All There Is to Life?
kn20|t|1975|Would You Welcome Some Good News?
kn21|t|1975|Your Future—Shaky? Or . . . Secure?
kn22|t|1976|How Crime and Violence Will Be Stopped
kn23|t|1976|Why So Much Suffering—If God Cares?
kn24|t|1977|The Family—Can It Survive?
kn25|t|1978|Why Are We Here?
kn26|t|1978|Relief From Pressure—Is It Possible?
kn27|t|1979|What Has Happened to Love?
kn28|t|1980|Hope for Ending Inflation, Sickness, Crime, War?
kn29|t|1981|Is a Happy Life Really Possible?
kn30|t|1981|Is Planet Earth Near the Brink?
kn31|t|1982|Are We Nearing Armageddon?
kn32|t|1983|A United, Happy Family—What Is the Key?
kn33|t|1985|Life—How Did It Get Here? By Evolution or by Creation?
kn34|t|1995|Why Is Life So Full of Problems?
kn35|t|1997|Will All People Ever Love One Another?
kn36|t|2000|The New Millennium—What Does the Future Hold for You?
kn37|t|2006|The End of False Religion Is Near!
kp|r|2004|Keep on the Watch!
kr|k|2014|God’s Kingdom Rules!
kt|t+|2008|Would You Like to Know the Truth?
ku|r|1983|From Kurukshetra to Armageddon—And Your Survival
la|r+|2001|A Satisfying Life—How to Attain It
lc|r+|2010|Was Life Created?
ld|r|2011|Listen to God
le|r|1982|Enjoy Life on Earth Forever!
lf|r+|2010|The Origin of Life—Five Questions Worth Asking
lfb|k+|2017|Lessons You Can Learn From the Bible
lff|k+|2021|Enjoy Life Forever!—An Interactive Bible Course
lffi|r+|2020|Enjoy Life Forever!—Introductory Bible Lessons
lfs|s|2026|Life Stories of Jehovah’s Witnesses
ljfac|s|2025|Learn From Jehovah’s Friends—Activities
ll|r+|2011|Listen to God and Live Forever
lmd|r|2023|Love People—Make Disciples
lp|k|1977|Life Does Have a Purpose
lr|k+|2003|Learn From the Great Teacher
lv|k+|2014|“Keep Yourselves in God’s Love”
lvs|k+|2017|How to Remain in God’s Love
mb|r+|2013|My Bible Lessons
mbs|r+|2026|Memorial Bible Reading Schedule
ml|r|1975|There Is Much More to Life
mn|r|1970|“Look! I Am Making All Things New”
mrt|s|2027|More Topics
my|k+|2004|My Book of Bible Stories
na|r|1984|The Divine Name That Will Endure Forever
nc|r|1971|When All Nations Collide, Head On, With God
nwt|b+|2013|New World Translation of the Holy Scriptures
nwtstg|k|2026|Glossary
nwtsty|b|2026|New World Translation of the Holy Scriptures (Study Edition)
od|k+|2019|Organized to Do Jehovah’s Will
og|r|1975|One World, One Government, Under God’s Sovereignty
ol|r+|2002|The Road to Everlasting Life—Have You Found It?
op|r|1990|Our Problems—Who Will Help Us Solve Them?
pc|r+|2009|Lasting Peace and Happiness—How to Find Them
pe|k|1989|You Can Live Forever in Paradise on Earth
ph|r+|2010|The Pathway to Peace and Happiness
pm|k|1972|Paradise Restored to Mankind—By Theocracy!
po|k|1974|God’s “Eternal Purpose” Now Triumphing for Man’s Good
pr|r|1993|What Is the Purpose of Life? How Can You Find It?
re|k|1988|Revelation—Its Grand Climax At Hand!
rh|b|1897|The Emphasized Bible
rj|r+|2015|Return to Jehovah
rk|r+|2010|Real Faith—Your Key to a Happy Life
rq|r|1996|What Does God Require of Us?
rr|k+|2018|Pure Worship of Jehovah—Restored At Last!
rs|k|1989|Reasoning From the Scriptures
rsg|o|2026|Research Guide
sc|r|1983|In Search of a Father
scl|k|2023|Scriptures for Christian Living
sg|k|1992|Theocratic Ministry School Guidebook
sh|k|1990|Mankind’s Search for God
si|k|1990|“All Scripture Is Inspired of God and Beneficial”
sj|r|1983|School and Jehovah’s Witnesses
sjj|k+|2026|“Sing Out Joyfully” to Jehovah
sl|k|1975|Man’s Salvation out of World Distress at Hand!
sn|k|2009|Sing to Jehovah
snnw|k|2016|Sing to Jehovah—New Songs
sp|r+|2005|Spirits of the Dead
su|k|1984|Survival Into a New Earth
sv|r|1970|Saving the Human Race—In the Kingdom Way
syr17|y+|2017|2017 Service Year Report of Jehovah’s Witnesses Worldwide
syr18|y+|2018|2018 Service Year Report of Jehovah’s Witnesses Worldwide
syr19|y+|2019|2019 Service Year Report of Jehovah’s Witnesses Worldwide
syr20|y+|2020|2020 Service Year Report of Jehovah’s Witnesses Worldwide
syr21|y+|2021|2021 Service Year Report of Jehovah’s Witnesses Worldwide
syr22|y|2022|2022 Service Year Report of Jehovah’s Witnesses Worldwide
syr23|y|2023|2023 Service Year Report of Jehovah’s Witnesses Worldwide
syr24|y|2024|2024 Service Year Report of Jehovah’s Witnesses Worldwide
syr25|y|2025|2025 Service Year Report of Jehovah’s Witnesses Worldwide
td|r|1997|Bible Topics for Discussion
te|k|1971|Listening to the Great Teacher
th|r+|2018|Apply Yourself to Reading and Teaching
ti|r|1989|Should You Believe in the Trinity?
tp|k|1986|True Peace and Security—How Can You Find It?
tp73|k|1973|True Peace and Security—From What Source?
tr|k|1981|The Truth That Leads to Eternal Life
ts|k|1974|Is This Life All There Is?
us|r|1978|Unseen Spirits—Do They Help Us? Or Do They Harm Us?
uw|k|1983|United in Worship of the Only True God
vi|r|1986|Victory Over Death—Is It Possible for You?
wcg|k+|2025|Walk Courageously With God
we|r+|2005|When Someone You Love Dies
wfg|r|2022|Wisdom From the Gospels
wi|r+|1992|Will There Ever Be a World Without War?
wj|r|1993|Why Should We Worship God in Love and Truth?
wt|k|2002|Worship the Only True God
yb00|y|2000|2000 Yearbook of Jehovah’s Witnesses
yb01|y|2001|2001 Yearbook of Jehovah’s Witnesses
yb02|y|2002|2002 Yearbook of Jehovah’s Witnesses
yb03|y|2003|2003 Yearbook of Jehovah’s Witnesses
yb04|y|2004|2004 Yearbook of Jehovah’s Witnesses
yb05|y|2005|2005 Yearbook of Jehovah’s Witnesses
yb06|y|2006|2006 Yearbook of Jehovah’s Witnesses
yb07|y|2007|2007 Yearbook of Jehovah’s Witnesses
yb08|y|2008|2008 Yearbook of Jehovah’s Witnesses
yb09|y|2009|2009 Yearbook of Jehovah’s Witnesses
yb10|y|2010|2010 Yearbook of Jehovah’s Witnesses
yb11|y+|2011|2011 Yearbook of Jehovah’s Witnesses
yb12|y+|2012|2012 Yearbook of Jehovah’s Witnesses
yb13|y+|2013|2013 Yearbook of Jehovah’s Witnesses
yb14|y+|2014|2014 Yearbook of Jehovah’s Witnesses
yb15|y+|2015|2015 Yearbook of Jehovah’s Witnesses
yb16|y+|2016|2016 Yearbook of Jehovah’s Witnesses
yb17|y+|2017|2017 Yearbook of Jehovah’s Witnesses
yb70|y|1970|1970 Yearbook of Jehovah’s Witnesses
yb71|y|1971|1971 Yearbook of Jehovah’s Witnesses
yb72|y|1972|1972 Yearbook of Jehovah’s Witnesses
yb73|y|1973|1973 Yearbook of Jehovah’s Witnesses
yb74|y|1974|1974 Yearbook of Jehovah’s Witnesses
yb75|y|1975|1975 Yearbook of Jehovah’s Witnesses
yb76|y|1976|1976 Yearbook of Jehovah’s Witnesses
yb77|y|1977|1977 Yearbook of Jehovah’s Witnesses
yb78|y|1978|1978 Yearbook of Jehovah’s Witnesses
yb79|y|1979|1979 Yearbook of Jehovah’s Witnesses
yb80|y|1980|1980 Yearbook of Jehovah’s Witnesses
yb81|y|1981|1981 Yearbook of Jehovah’s Witnesses
yb82|y|1982|1982 Yearbook of Jehovah’s Witnesses
yb83|y|1983|1983 Yearbook of Jehovah’s Witnesses
yb84|y|1984|1984 Yearbook of Jehovah’s Witnesses
yb85|y|1985|1985 Yearbook of Jehovah’s Witnesses
yb86|y|1986|1986 Yearbook of Jehovah’s Witnesses
yb87|y|1987|1987 Yearbook of Jehovah’s Witnesses
yb88|y|1988|1988 Yearbook of Jehovah’s Witnesses
yb89|y|1989|1989 Yearbook of Jehovah’s Witnesses
yb90|y|1990|1990 Yearbook of Jehovah’s Witnesses
yb91|y|1991|1991 Yearbook of Jehovah’s Witnesses
yb92|y|1992|1992 Yearbook of Jehovah’s Witnesses
yb93|y|1993|1993 Yearbook of Jehovah’s Witnesses
yb94|y|1994|1994 Yearbook of Jehovah’s Witnesses
yb95|y|1995|1995 Yearbook of Jehovah’s Witnesses
yb96|y|1996|1996 Yearbook of Jehovah’s Witnesses
yb97|y|1997|1997 Yearbook of Jehovah’s Witnesses
yb98|y|1998|1998 Yearbook of Jehovah’s Witnesses
yb99|y|1999|1999 Yearbook of Jehovah’s Witnesses
yc|r+|2014|Teach Your Children
yi|t|2002|Youths—What Will You Do With Your Life?
yp|k|1989|Questions Young People Ask—Answers That Work
yp1|k|2011|Questions Young People Ask—Answers That Work, Volume 1
yp2|k|2008|Questions Young People Ask—Answers That Work, Volume 2
ypq|r+|2016|Answers to 10 Questions Young People Ask
yy|k|1976|Your Youth—Getting the Best out of It
''';
