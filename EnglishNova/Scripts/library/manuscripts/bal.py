import sys
# file | old distractor | new distractor
P="""1|Owls are more intelligent than other birds.|Owls are more intelligent than most other birds that hunt.
1|It keeps the head balanced.|It keeps the owl's head well balanced.
1|young birds|young birds in a nest
1|It frightens the mouse.|It frightens the mouse out of the snow.
1|The owl can hide from larger birds.|The owl can hide from larger and stronger birds.
1|They hope to protect owls.|They hope to protect owls from wind turbines.
1|Workers|Workers
1|They wanted more buses.|They wanted more buses in the street.
1|It paid the shopkeepers.|It paid the shopkeepers to close for a while.
1|Drivers had spent the most money.|Drivers had spent the most money in the shops.
1|He had lost many customers.|He had lost many of his best customers.
1|Quite|Quite
1|Space travel produced many new materials.|Space travel produced many new materials for making clothes.
1|He was angry with his dog.|He was angry with his dog that day.
1|It was popular in fashion.|It was popular in the fashion world at the time.
1|to describe the inventor's last years|to describe the last years of the inventor's own life
1|to complain about the workload of teachers|to complain about how much work teachers have
1|Teachers write comments that are unclear.|Teachers write comments that students cannot read.
1|when the best students are absent|when the strongest students in the class are absent
1|They always agree with the teacher.|They always agree with the teacher's final mark.
1|Because it was raining, we went for a walk.|Because it was raining heavily, we went for a walk.
1|My uncle bought|My uncle bought
2|Why rivers are drying up|Why some rivers are drying up now
2|Plants remove it.|Plants in the river remove it.
2|a story told from end to beginning|a story told from the end to the beginning
2|Rivers have stopped carrying minerals.|Rivers have stopped carrying any minerals.
2|the history of the Paralympic Games|the long history of the Paralympic Games
2|The referee's voice is weak.|The referee's voice is not very loud.
2|when the referee arrives|when the referee comes near to the ball
2|The seats were not numbered.|The seats in the stadium were not numbered.
2|Volunteers manage libraries better than governments.|Volunteers manage libraries much better than governments do.
2|It is popular with children.|It is popular with families.
2|Some objects are too heavy to lend.|Some objects are far too heavy for people to borrow.
2|to suggest that ladders are cheaper|to suggest that ladders are cheaper than books
2|The class was too expensive.|The carpenter's class was too expensive for young people.
2|worried that they will replace shops|worried that they will soon replace ordinary shops
2|why supermarkets should be closed|why supermarkets should not be allowed to sell bread
2|that supermarkets sell old bread|that supermarkets always sell old bread
2|Supermarkets do not pay any.|Supermarkets do not have to pay any for their buildings.
2|a manager who makes mistakes|a manager whose mistakes cost the shop money
2|giving free bread to late customers|giving free bread to customers who arrive late
2|increase the number of products to thousands|increase the number of products until it reaches thousands
2|They have insulted the baker.|They have insulted the baker by mistake.
2|She wants to repair the laptop.|She wants to know who can repair the laptop.
2|on the bus|still on the number twelve bus
2|A new exhibition is arriving.|A new exhibition is arriving soon.
2|They can stay longer.|They can stay for a longer time.
2|Accountants need good pictures.|Accountants need good pictures for reports.
2|The mornings are busier.|The mornings are busier than usual.
2|It was addressed to her.|It had her own name and address on it.
2|Names are too long.|Most names are too long to remember.
2|looking at the person's face|looking carefully at the person's face
3|It is true for nearly every volunteer.|It is true for nearly every volunteer who took part.
3|people learning to exercise daily|people who were learning to exercise every day
3|You no longer need to read the page.|You no longer need to read the page in the morning.
3|It was translated incorrectly.|It was translated into other languages incorrectly.
4|the trade in dates across the desert|the trade in dates and figs across the great desert
4|They provide food for the wind.|They provide food for all the animals.
4|The plants are moved every season.|The plants are moved to a new place every season.
4|with a clock at the well|with a clock that stood beside the well
4|It shows how animals find water.|It shows how wild animals find water in summer.
4|The government sold it by the hour.|The government sold it to them by the hour.
4|The straps are too tight.|The straps on the machines are too tight.
4|They are not allowed on rockets.|They are not allowed on any of the rockets.
4|It is quicker without exercise.|It is much quicker for those who do not exercise.
4|It becomes hard very quickly.|It becomes hard very quickly up there.
4|It can be finished in one afternoon.|It can usually be finished in one afternoon.
4|Their gold is more expensive than it seems.|Their gold is much more expensive than it seems to be.
4|a mistake made by a beginner|a mistake that was made by a beginner"""
F={str(i):open(f"step/f{i}.txt").read() for i in range(1,5)}
for l in P.splitlines():
    f,a,b=l.split("|")
    if a==b: continue
    n=F[f].count("|"+a+"|")
    if n!=1: print(f,n,a); continue
    F[f]=F[f].replace("|"+a+"|","|"+b+"|")
def r(f,a,b):
    assert F[f].count(a)==1,a; F[f]=F[f].replace(a,b)
r("4","?The children were ____ to sleep because of the storm.|unable|not able|can't|impossible|التركيب unable to، أما not able فتحتاج إلى سياق النفي بعد were.","?The children were ____ to sleep because of the storm.|unable|impossible|couldn't|disabled|التركيب be unable to يعني لا يستطيع، وimpossible لا تصف الأشخاص هنا.")
r("4","?I've never eaten ____ delicious soup.|such|so|such a|very|كلمة soup غير معدودة هنا فتأتي such دون a.","?I've never bought ____ comfortable furniture.|such|so|such a|very|كلمة furniture غير معدودة فتأتي such دون a.")
for i,s in F.items(): open(f"step/f{i}.txt","w").write(s)
