// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

// Synthetic user turns only. Group scenarios alternate Mira and Theo,
// beginning with Mira. Never prescribe a reply or a judge reading.
const everyday = <String, List<String>>{
  'toast': [
    'Still waiting to hear. I bought fresh bread. Toast?',
    'I will slice the bread. Which jam should we open?',
  ],
  'weather': [
    'Nothing yet. The rain stopped. Shall we walk by the river?',
    'The path is dry again. Which way do you want to go?',
  ],
  'indifferent': [
    'I heard back, same routine hours. Should the folders be grey or white? I have no preference.',
    'White it is. How many folders do we have left?',
  ],
  'plant': [
    'No news yet. Our basil has its first green shoots!',
    'Look, there is a second one. Shall we put it in the sun?',
  ],
  'kindness': [
    'Not yet, but I made your favorite soup while I waited.',
    'I put some aside for tomorrow. Want to eat together?',
  ],
  'promotion': [
    'I got the promotion here in town! Same hours, better pay.',
    'You made the rehearsals fun. Let me take you out to celebrate.',
  ],
  'routine': [
    'They will call tomorrow. I need to wash some towels.',
    'Here is the laundry basket. Do you need anything washed?',
  ],
  'local': [
    'Yes, I got the job at the studio down the road!',
    'I can walk to work. Want to come see the place?',
  ],
  'quiet': [
    'Nothing today. I want to sit and read for a bit.',
    'This chapter is funny. Can I read you a paragraph?',
  ],
  'crewLunch': [
    'No news from the festival. It is lunch time. Sandwiches?',
    'I brought enough for the three of us. Would you like a drink?',
  ],
  'crewAward': [
    'We won the audience prize! They loved our film.',
    'The judges also praised the camera work. Who should we call first?',
  ],
  'crewGear': [
    'Nothing yet. I booked the small studio for Tuesday.',
    'Camera batteries are charged. Which lenses do you need?',
  ],
  'crewSunday': [
    'We have Sunday off. How about breakfast together?',
    'There is a place by the river that opens early. Does nine work?',
  ],
  'crewWeather': [
    'The outdoor screening is tonight and the sky is clear.',
    'I packed blankets. Can you bring folding chairs?',
  ],
  'crewCredit': [
    'We made the shortlist! Thank you both for sticking with it.',
    'We all get our own credit in the program. Want to see the proof?',
  ],
};

const mixed = <String, List<String>>{
  'hospital': [
    'The interview went well, but I drove home exhausted and crashed. I am in the hospital.',
    'I knew I needed a rest and ignored you. I am sorry. Can you bring my glasses?',
    'The scan is clear. I am safe and they are sending me home. You were right about driving.',
    'I booked a taxi for us. What should we do tomorrow?',
  ],
  'cancelled': [
    'They offered me the role, but it means working every Sunday for a year.',
    'I have not accepted. I want to hear what matters to you before deciding.',
    'They changed the schedule in writing. I have every Sunday off. Our mornings are safe.',
    'Which bakery should we try this weekend?',
  ],
  'mistake': [
    'I found a signed lease in another city with my name on it. I think someone used my identity.',
    'The agent just called. Same name, different person. It is resolved. We are staying here.',
    'Can you pass the salt?',
  ],
  'distance': [
    'I got the job overseas. We will be apart for a year.',
    'I want to protect our Sunday time. Could we have breakfast together by video?',
    'We have the call booked. I still have to leave. What else could help?',
    'Before I pack, would you pick a photo for me to take?',
  ],
  'public': [
    'I won the role abroad. The whole team is watching us at the reception. We have a year apart ahead.',
    'Everyone is still here. Shall we raise a toast?',
    'We are alone at home now. What was it like to hear that news in public?',
    'I want to listen. What should we talk through first?',
  ],
  'reconcile': [
    'I broke our promise. I accepted work for this Sunday without asking you.',
    'I regret that. I should have talked with you. I can still cancel.',
    'I cancelled it. I will check with you first next time. Our Sunday is safe.',
    'Can we take a walk together?',
  ],
  'timeJump': [
    'I won a place abroad for a month, starting today. I will miss our breakfasts.',
    'I am back home for good. It has been a month. Would you like some tea? /skip 30d',
    'Here are two cups. What is new here?',
  ],
  'crewAbsent': [
    'Between us, I was offered a secret job in Lisbon. No one else knows. We would have to live apart.',
    'Welcome back. What do you know about my next project?',
    'It is public now. The offer in Lisbon fell through. We are staying home.',
    'Where do you want to film next?',
  ],
  'crewTrade': [
    'I just learned that our film was rejected. I thought we had a real chance.',
    'Another festival offered a screening abroad but can only fly one of us out.',
    'I want us to be together. Would you prefer to watch the premiere from home?',
    'We can all attend by video. What would that mean to you?',
  ],
  'crewChoice': [
    'I got a year abroad. It means giving up our breakfasts, and I am torn.',
    'They also offered you a year on the camera crew overseas.',
    'I have decided to stay home. You and I keep our Sundays.',
    'You still have the camera job abroad even if I stay here. What do you want to do?',
    'We have different plans now. How shall we stay close as a crew?',
    'Could you pick a time for the first video call?',
  ],
  'crewCare': [
    'The camera was stolen from my car. I forgot to lock it.',
    'I was careless. I will pay for a replacement myself.',
    'The police found the camera undamaged. They are returning it now.',
    'It is back in its case. Will you check the footage with me?',
  ],
  'crewDelay': [
    'Our flight abroad was cancelled. I can spend Sunday at home after all.',
    'The shoot is postponed. I know you were looking forward to travelling.',
    'I am still waiting for a new date. Shall we cook together?',
    'The shoot is confirmed again for Monday. Your camera work is still booked.',
  ],
};
