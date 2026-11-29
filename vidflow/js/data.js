/* VidFlow – catalog of videos.
 * "local" videos are bundled in /media and always work (even offline).
 * "online" videos stream from public sample-video hosts; if a host is down
 * the player tries the next URL in `src`.
 */
(function () {
  const GTV = 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/';
  const TV = 'https://test-videos.co.uk/vids/';

  const channels = {
    'VidFlow Studio':   { color: '#7c5cff', about: 'Generative art clips made specially for VidFlow.' },
    'Pixel Lab':        { color: '#18c8ff', about: 'Cellular automata, simulations and pixel experiments.' },
    'Blender Foundation': { color: '#f58220', about: 'Open movies made with the free 3D software Blender.' },
    'Big Screen Clips': { color: '#ff4f8b', about: 'Short cinematic clips made for big screens.' },
    'Garage Reviews':   { color: '#ffd166', about: 'Cars, road trips and honest reviews.' },
    'Nature Loops':     { color: '#3ddc97', about: 'Calm nature footage to relax to.' }
  };

  const videos = [
    { id: 'fractal', title: 'Fractal Dive – 40 seconds into infinity', channel: 'VidFlow Studio', cat: 'Art',
      src: ['media/fractal.mp4'], poster: 'media/fractal.jpg', local: true, views: 18420, days: 2,
      tags: ['mandelbrot', 'fractal', 'math', 'zoom', 'art'],
      desc: 'A smooth dive into the Mandelbrot set, rendered frame by frame.\n\nEvery pixel is computed with math – no camera involved.\n\n#fractal #math #art' },
    { id: 'life', title: "Conway's Game of Life – Neon Edition", channel: 'Pixel Lab', cat: 'Science',
      src: ['media/life.mp4'], poster: 'media/life.jpg', local: true, views: 9612, days: 5,
      tags: ['game of life', 'simulation', 'pixels', 'cellular automata'],
      desc: 'Cells are born, survive and die according to four simple rules.\nWatch whole civilisations of pixels rise and fall.' },
    { id: 'gradients', title: 'Chill Gradients · 30 sec relax loop', channel: 'VidFlow Studio', cat: 'Music',
      src: ['media/gradients.mp4'], poster: 'media/gradients.jpg', local: true, views: 50211, days: 9,
      tags: ['relax', 'lofi', 'chill', 'gradient', 'music'],
      desc: 'Soft moving colours with a calm chord. Put it on loop and breathe.' },
    { id: 'rule110', title: 'Rule 110: the simplest computer in the world', channel: 'Pixel Lab', cat: 'Science',
      src: ['media/rule110.mp4'], poster: 'media/rule110.jpg', local: true, views: 3302, days: 14,
      tags: ['rule 110', 'turing complete', 'automata', 'science'],
      desc: 'Rule 110 is an elementary cellular automaton that is Turing complete. Each row is the next generation.' },

    { id: 'bbb', title: 'Big Buck Bunny – Open Movie', channel: 'Blender Foundation', cat: 'Animation',
      src: [GTV + 'BigBuckBunny.mp4', TV + 'bigbuckbunny/mp4/h264/720/Big_Buck_Bunny_720_10s_30MB.mp4'],
      poster: GTV + 'images/BigBuckBunny.jpg', views: 1204331, days: 120,
      tags: ['animation', 'blender', 'movie', 'bunny', 'cartoon'],
      desc: 'Big Buck Bunny tells the story of a giant rabbit with a heart bigger than himself.\n\nLicensed under Creative Commons Attribution 3.0 – (c) Blender Foundation, peach.blender.org' },
    { id: 'sintel', title: 'Sintel – Open Movie', channel: 'Blender Foundation', cat: 'Animation',
      src: [GTV + 'Sintel.mp4', TV + 'sintel/mp4/h264/720/Sintel_720_10s_30MB.mp4'],
      poster: GTV + 'images/Sintel.jpg', views: 884120, days: 210,
      tags: ['animation', 'blender', 'dragon', 'movie', 'fantasy'],
      desc: 'A lonely young woman, Sintel, helps and befriends a dragon.\n\n(c) Blender Foundation, durian.blender.org – CC BY 3.0' },
    { id: 'elephants', title: 'Elephants Dream – the first open movie', channel: 'Blender Foundation', cat: 'Animation',
      src: [GTV + 'ElephantsDream.mp4'], poster: GTV + 'images/ElephantsDream.jpg', views: 412004, days: 400,
      tags: ['animation', 'blender', 'movie', 'surreal'],
      desc: 'The first open movie, made entirely with open-source tools.\n\n(c) Blender Foundation – CC BY 2.5' },
    { id: 'tears', title: 'Tears of Steel – Sci-fi short film', channel: 'Blender Foundation', cat: 'Movies',
      src: [GTV + 'TearsOfSteel.mp4'], poster: GTV + 'images/TearsOfSteel.jpg', views: 730550, days: 300,
      tags: ['sci-fi', 'vfx', 'robots', 'movie', 'blender'],
      desc: 'A group of warriors and scientists gather at the Oude Kerk in Amsterdam to stage a crucial event from the past.\n\n(c) Blender Foundation, mango.blender.org – CC BY 3.0' },
    { id: 'jellyfish', title: 'Jellyfish – 4K relaxing ocean clip', channel: 'Nature Loops', cat: 'Nature',
      src: [TV + 'jellyfish/mp4/h264/720/Jellyfish_720_10s_30MB.mp4'], views: 66010, days: 30,
      tags: ['nature', 'ocean', 'relax', 'jellyfish', 'sea'],
      desc: 'Jellyfish drifting through blue water. Perfect background for studying.' },
    { id: 'blazes', title: 'For Bigger Blazes', channel: 'Big Screen Clips', cat: 'Movies',
      src: [GTV + 'ForBiggerBlazes.mp4'], poster: GTV + 'images/ForBiggerBlazes.jpg', views: 120400, days: 60,
      tags: ['tv', 'big screen', 'fire'], desc: 'A short clip made for the big screen.' },
    { id: 'escapes', title: 'For Bigger Escapes', channel: 'Big Screen Clips', cat: 'Travel',
      src: [GTV + 'ForBiggerEscapes.mp4'], poster: GTV + 'images/ForBiggerEscapes.jpg', views: 98012, days: 61,
      tags: ['travel', 'escape', 'big screen'], desc: 'Escape to somewhere bigger.' },
    { id: 'fun', title: 'For Bigger Fun', channel: 'Big Screen Clips', cat: 'Comedy',
      src: [GTV + 'ForBiggerFun.mp4'], poster: GTV + 'images/ForBiggerFun.jpg', views: 77120, days: 62,
      tags: ['fun', 'comedy', 'big screen'], desc: 'More fun on a bigger screen.' },
    { id: 'joyrides', title: 'For Bigger Joyrides', channel: 'Big Screen Clips', cat: 'Cars',
      src: [GTV + 'ForBiggerJoyrides.mp4'], poster: GTV + 'images/ForBiggerJoyrides.jpg', views: 65400, days: 63,
      tags: ['cars', 'drive', 'big screen'], desc: 'Joyrides look better big.' },
    { id: 'meltdowns', title: 'For Bigger Meltdowns', channel: 'Big Screen Clips', cat: 'Comedy',
      src: [GTV + 'ForBiggerMeltdowns.mp4'], poster: GTV + 'images/ForBiggerMeltdowns.jpg', views: 54200, days: 64,
      tags: ['comedy', 'big screen'], desc: 'Meltdowns, now in widescreen.' },
    { id: 'subaru', title: 'Subaru Outback on street and dirt', channel: 'Garage Reviews', cat: 'Cars',
      src: [GTV + 'SubaruOutbackOnStreetAndDirt.mp4'], poster: GTV + 'images/SubaruOutbackOnStreetAndDirt.jpg', views: 230100, days: 90,
      tags: ['cars', 'review', 'subaru', 'offroad'], desc: 'Taking the Outback from city streets to dirt roads.' },
    { id: 'gti', title: 'Volkswagen GTI Review', channel: 'Garage Reviews', cat: 'Cars',
      src: [GTV + 'VolkswagenGTIReview.mp4'], poster: GTV + 'images/VolkswagenGTIReview.jpg', views: 310440, days: 95,
      tags: ['cars', 'review', 'volkswagen', 'gti'], desc: 'Is the GTI still the king of hot hatches?' },
    { id: 'bullrun', title: 'We Are Going On Bullrun', channel: 'Garage Reviews', cat: 'Travel',
      src: [GTV + 'WeAreGoingOnBullrun.mp4'], poster: GTV + 'images/WeAreGoingOnBullrun.jpg', views: 190220, days: 100,
      tags: ['cars', 'rally', 'road trip', 'travel'], desc: 'Packing up for the rally of a lifetime.' },
    { id: 'grand', title: 'What car can you get for a grand?', channel: 'Garage Reviews', cat: 'Cars',
      src: [GTV + 'WhatCarCanYouGetForAGrand.mp4'], poster: GTV + 'images/WhatCarCanYouGetForAGrand.jpg', views: 401120, days: 110,
      tags: ['cars', 'budget', 'cheap car'], desc: 'We set a budget of one thousand and went shopping.' }
  ];

  const shorts = [
    { id: 's-zoom', title: 'This zoom never ends 🤯 #fractal', channel: 'VidFlow Studio', src: ['media/short-zoom.mp4'], poster: 'media/short-zoom.jpg', likes: 12400 },
    { id: 's-vibes', title: 'Colour vibes for your feed ✨', channel: 'VidFlow Studio', src: ['media/short-vibes.mp4'], poster: 'media/short-vibes.jpg', likes: 8020 },
    { id: 's-life', title: 'Pixels that are ALIVE 👾', channel: 'Pixel Lab', src: ['media/short-life.mp4'], poster: 'media/short-life.jpg', likes: 5310 },
    { id: 's-blazes', title: 'Big screen energy 🔥', channel: 'Big Screen Clips', src: [GTV + 'ForBiggerBlazes.mp4'], poster: GTV + 'images/ForBiggerBlazes.jpg', likes: 3100 },
    { id: 's-joy', title: 'Weekend joyride 🚗', channel: 'Big Screen Clips', src: [GTV + 'ForBiggerJoyrides.mp4'], poster: GTV + 'images/ForBiggerJoyrides.jpg', likes: 2290 },
    { id: 's-jelly', title: 'Calm jellyfish 🌊', channel: 'Nature Loops', src: [TV + 'jellyfish/mp4/h264/360/Jellyfish_360_10s_1MB.mp4'], likes: 1800 }
  ];

  window.VF = window.VF || {};
  VF.data = { channels, videos, shorts };
})();
