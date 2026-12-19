var BRACKETED_NOISE=/\s*[([][^)\]]*\b(remaster(ed)?|remix|live|acoustic|version|edit|mix|mono|stereo|deluxe|bonus|expanded|explicit|clean|radio|instrumental|karaoke|demo|take|session|anniversary|feat\.?|featuring|with|official|video|audio|visuali[sz]er|lyrics?|hd|hq|4k|8k|mv|m\/v|color coded|soundtrack|ost|reprise|slowed|reverb|sped up|nightcore|cover)\b[^)\]]*[)\]]/gi;
var TRAILING_NOISE=/\s+[-–—]\s+(?:(?:19|20)\d{2}\s+)?(?:remaster(?:ed)?|radio edit|single version|album version|live|mono|stereo|re-?recorded|official (?:music )?video|official audio|lyric video|visuali[sz]er|color coded|audio|hd|hq|4k|8k|mv|m\/v)(?:\s+(?:version|edit|mix|remaster(?:ed)?|(?:19|20)\d{2}))?\s*$/i;
var NOISE_WORD=/\b(remaster(ed)?|remix|live|acoustic|version|edit|mix|mono|stereo|deluxe|bonus|expanded|explicit|clean|radio|instrumental|karaoke|demo|take|session|anniversary|feat\.?|featuring|official|video|audio|visuali[sz]er|lyrics?|hd|hq|4k|8k|mv|m\/v|color coded|soundtrack|ost|reprise|slowed|reverb|sped up|nightcore|cover)\b/i;
var TRAILING_BARE=/\s+(?:lyrics?|official (?:music )?video|official audio|lyric video|visuali[sz]er)\s*$/i;var FEATURING=/\s+[-(]?\s*\b(feat|ft|featuring)\b\.?\s+.*$/i;var PIPE_SPLIT=/\s*[|｜]\s*/;
var TRACK_NUMBER=/^\s*(?:track\s*)?(?:#\s*)?\d{1,3}\s*[.)\-–—]\s+/i;var DISPOSABLE=/[\u200b\u2060-\u2064\ufeff]/g;function trim(value){return String(value===undefined||value===null?"":value).trim()}
function cleanTitle(title,artist){var original=trim(title);var cleaned=original.replace(DISPOSABLE,"").trim();var name=cleanArtist(artist);if(name!==""){var escaped=name.replace(/[.*+?^${}()|[\]\\]/g,
"\\$&");cleaned=cleaned.replace(new RegExp("^\\s*"+escaped+"\\s*[-–—:]\\s*","i"),"")}cleaned=cleaned.replace(TRACK_NUMBER,"");cleaned=cleaned.replace(BRACKETED_NOISE," ");cleaned=cleaned.replace(TRAILING_NOISE,
"");cleaned=cleaned.replace(TRAILING_BARE,"");cleaned=cleaned.replace(FEATURING,"");var parts=cleaned.split(PIPE_SPLIT);if(parts.length>1){for(var i=0;i<parts.length;i++){if(parts[i]!==""&&!NOISE_WORD.test(parts[i])){
cleaned=parts[i];break}}}cleaned=cleaned.replace(/\s+/g," ").trim();return cleaned||original}function cleanArtist(artist){var original=trim(artist);var cleaned=original.replace(DISPOSABLE,
"").trim().replace(FEATURING,"").replace(/\s+[-–—]\s+topic\s*$/i,"").replace(/^by\s+/i,"").split(";")[0].trim();return cleaned||original}function fold(value){var text=trim(value).toLowerCase();
try{text=text.normalize("NFD").replace(/[\u0300-\u036f]/g,"")}catch(e){}return text}var PUNCT=/[\s\-–—_.,!?;:'"“”‘’`´()[\]{}<>\/\\|*#@&+~=…·•«»¿¡、。，．・：；？！「」『』【】]/g;function normalize(value){
return fold(value).replace(/['’`]/g,"").replace(/&/g," and ").replace(/[^a-z0-9]+/g," ").trim()}function compact(value){return fold(value).replace(/&/g,"and").replace(PUNCT,"").trim()}
function looseMatch(left,right){var a=normalize(left);var b=normalize(right);if(a&&b&&(a===b||a.indexOf(b)!==-1||b.indexOf(a)!==-1))return true;var ca=compact(left);var cb=compact(right);
if(!ca||!cb)return false;return ca===cb||ca.indexOf(cb)!==-1||cb.indexOf(ca)!==-1}function tokens(value){var text=normalize(value);return text===""?[]:text.split(" ")}function similarity(left,
right){var a=tokens(left);var b=tokens(right);var ca=compact(left);var cb=compact(right);if(!ca||!cb)return 0;if(ca===cb)return 1;var score=0;if(a.length&&b.length){var hits=0;for(var i=0;
i<a.length;i++)if(b.indexOf(a[i])!==-1)hits++;score=hits/Math.max(a.length,b.length)}var contain=ca.indexOf(cb)!==-1||cb.indexOf(ca)!==-1;if(contain)score=Math.max(score,Math.min(ca.length,
cb.length)/Math.max(ca.length,cb.length));if(score===0&&ca.length>1&&cb.length>1){var grams={};var total=0;for(var i=0;i<ca.length-1;i++){grams[ca.substr(i,2)]=(grams[ca.substr(i,2)]||0)+1;
total++}var common=0;for(var j=0;j<cb.length-1;j++){var gram=cb.substr(j,2);if(grams[gram]){grams[gram]--;common++}}if(total>0)score=2*common/(total+cb.length-1)}return Math.max(0,
Math.min(1,score))}function scoreCandidate(candidate,artist,title,duration,album){if(!candidate)return-1;var titleScore=similarity(candidate.trackName,title);if(titleScore<.55)return-1;
var score=Math.round(titleScore*300);if(artist){var artistScore=similarity(candidate.artistName,artist);if(artistScore>=.9||looseMatch(candidate.artistName,artist))score+=1e3;else score+=Math.round(artistScore*320)}
if(album&&looseMatch(candidate.albumName,album))score+=40;if(duration>0&&candidate.duration>0){var drift=Math.abs(Number(candidate.duration)-Number(duration));if(drift<=3)score+=300;
else if(drift<=30)score+=Math.round((30-drift)*10);else score-=Math.min(500,Math.round((drift-30)*5))}if(candidate.syncedLyrics)score+=200;else if(candidate.plainLyrics)score+=50;return score}
function pickCandidate(results,artist,title,duration,album){var best=null;var bestScore=-1;var list=Array.isArray(results)?results:[];for(var i=0;i<list.length&&i<50;i++){var score=scoreCandidate(list[i],
artist,title,duration,album);if(score>bestScore){best=list[i];bestScore=score}}return bestScore<0?null:best}function uniqueStrings(values,limit){var out=[];for(var i=0;i<values.length;
i++){var value=trim(values[i]);if(value===""||out.indexOf(value)!==-1)continue;out.push(value);if(limit&&out.length>=limit)break}return out}function splitTitleArtist(title){var text=trim(title);
var parts=text.split(/\s+[-–—]\s+/);if(parts.length<2)return null;var left=trim(parts[0]);var right=trim(parts.slice(1).join(" - "));if(left===""||right==="")return null;return{left,
right}}function titleVariants(title,artist){var raw=trim(title);var name=cleanArtist(artist);var clean=cleanTitle(raw,name);var split=splitTitleArtist(raw);var values=[clean];if(split&&name==="")values.push(cleanTitle(split.right,
name));values.push(cleanTitle(raw));if(split)values.push(cleanTitle(split.left,name));values.push(raw);return uniqueStrings(values,4)}function artistVariants(artist,title,albumArtist){
var primary=cleanArtist(artist);var values=[primary,cleanArtist(albumArtist)];if(primary===""||primary.toLowerCase()==="unknown artist"){var split=splitTitleArtist(title);if(split){
values.push(cleanArtist(split.left));values.push(cleanArtist(split.right))}}values.push(trim(artist));return uniqueStrings(values,4)}function queryPairs(title,artist,albumArtist){var raw=trim(title);
var primary=cleanArtist(artist);var album=cleanArtist(albumArtist);var pairs=[];function add(name,song){var cleanName=trim(name);var cleanSong=trim(song);if(cleanName===""||cleanSong==="")return;
for(var i=0;i<pairs.length;i++)if(compact(pairs[i].artist)===compact(cleanName)&&compact(pairs[i].title)===compact(cleanSong))return;pairs.push({artist:cleanName,title:cleanSong})}
add(primary,cleanTitle(raw,primary));if(album!==""&&compact(album)!==compact(primary))add(album,cleanTitle(raw,primary));var split=splitTitleArtist(raw);if(split){add(cleanArtist(split.left),
cleanTitle(split.right));add(cleanArtist(split.right),cleanTitle(split.left))}return pairs.slice(0,4)}function cacheKey(title,artist,album,duration){var length=Number(duration);var bucket=length>0?Math.round(length/5)*5:0;
return compact(title)+"|"+compact(artist)+"|"+compact(album)+"|"+bucket}var TIMESTAMP_SOURCE="\\[(\\d+):(\\d{1,2})(?:[.:](\\d+))?\\]";var WORD_SOURCE="<(\\d+):(\\d{1,2})(?:[.:](\\d+))?>";
var OFFSET_TAG=/\[offset:\s*([+-]?\d+)\s*\]/i;function stampSeconds(minutes,seconds,fraction){var frac=fraction?Number("0."+fraction):0;return Number(minutes)*60+Number(seconds)+frac}
function parseWordStamps(body,baseTime){var words=[];var re=new RegExp(WORD_SOURCE,"g");var marks=[];var match;while((match=re.exec(body))!==null){marks.push({time:stampSeconds(match[1],
match[2],match[3]),start:match.index,end:re.lastIndex})}if(!marks.length)return words;var prefix=body.slice(0,marks[0].start);if(trim(prefix)!=="")words.push({time:Number(baseTime)||0,
text:prefix});for(var i=0;i<marks.length;i++){var start=marks[i].end;var end=i+1<marks.length?marks[i+1].start:body.length;var text=body.slice(start,end);if(trim(text)==="")continue;
words.push({time:marks[i].time,text})}return words}function parseSynced(text){var source=String(text||"").replace(/^\ufeff/,"").replace(/\r\n?/g,"\n").split("\n");var offset=0;var offsetMatch=source.join("\n").match(OFFSET_TAG);
if(offsetMatch)offset=(Number(offsetMatch[1])||0)/1e3;var lines=[];var timestamp=new RegExp(TIMESTAMP_SOURCE,"g");for(var i=0;i<source.length;i++){var raw=source[i];var times=[];var cursor=0;
var match;timestamp.lastIndex=0;while((match=timestamp.exec(raw))!==null){if(match.index!==cursor)break;cursor=timestamp.lastIndex;times.push(stampSeconds(match[1],match[2],match[3]))}
if(!times.length)continue;var body=raw.slice(cursor);var words=parseWordStamps(body,times[0]);var display="";if(words.length){for(var w=0;w<words.length;w++)display+=words[w].text}
else{display=body.replace(new RegExp(WORD_SOURCE,"g"),"")}display=display.replace(/\s+/g," ").trim().slice(0,220);if(display==="")continue;for(var t=0;t<times.length;t++){var shift=t===0?0:times[t]-times[0];
var lineWords=[];for(var k=0;k<words.length;k++){lineWords.push({time:Math.max(0,words[k].time+shift),text:words[k].text})}lines.push({time:Math.max(0,times[t]),text:display,words:lineWords}
)}}lines.sort(function(a,b){return a.time-b.time});if(offset!==0){for(var n=0;n<lines.length;n++){lines[n].time=Math.max(0,lines[n].time-offset);for(var m=0;m<lines[n].words.length;
m++)lines[n].words[m].time=Math.max(0,lines[n].words[m].time-offset)}}var unique=[];var last=null;for(var u=0;u<lines.length;u++){if(last&&Math.abs(lines[u].time-last.time)<.001&&lines[u].text===last.text)continue;
unique.push(lines[u]);last=lines[u]}return unique}function estimateLineSeconds(text){var words=String(text||"").split(/\s+/).length||1;return Math.max(1.6,Math.min(10,words*.42+.6))}
function finalizeLines(lines,duration){var out=[];for(var i=0;i<lines.length;i++){var line=lines[i];var next=i+1<lines.length?lines[i+1].time:duration>0?duration:line.time+estimateLineSeconds(line.text);
var end=Math.max(line.time+.35,next);var words=[];if(line.words&&line.words.length){for(var w=0;w<line.words.length;w++){var word=line.words[w];var wordEnd=w+1<line.words.length?line.words[w+1].time:Math.min(end,
word.time+Math.max(.6,word.text.replace(/\s/g,"").length*.22));words.push({time:word.time,end:Math.max(word.time+.08,wordEnd),text:word.text})}}else{var chunks=line.text.match(/\S+\s*/g)||[line.text];
var singEnd=Math.min(end,line.time+Math.max(1.4,Math.min(12,chunks.length*.62)));var weights=[];var total=0;for(var c=0;c<chunks.length;c++){var weight=Math.max(1,chunks[c].replace(/\s/g,
"").length);weights.push(weight);total+=weight}var at=line.time;for(var d=0;d<chunks.length;d++){var span=total>0?(singEnd-line.time)*(weights[d]/total):0;var wordStart=at;at+=Math.max(.08,
span);words.push({time:wordStart,end:Math.min(singEnd,Math.max(wordStart+.08,at)),text:chunks[d]})}if(words.length)words[words.length-1].end=Math.max(words[words.length-1].time+.08,
singEnd)}out.push({time:line.time,end,text:line.text,words})}return out}function activeLine(lines,position){var list=lines||[];var at=Number(position)||0;var low=0;var high=list.length-1;
var found=-1;while(low<=high){var mid=low+high>>1;if(list[mid].time<=at){found=mid;low=mid+1}else{high=mid-1}}return found}function wordProgress(line,position){var words=line&&line.words?line.words:[];
var at=Number(position)||0;var low=0;var high=words.length-1;var index=-1;while(low<=high){var mid=low+high>>1;if(words[mid].time<=at){index=mid;low=mid+1}else{high=mid-1}}var fraction=0;
if(index>=0){var word=words[index];var span=Math.max(.12,Number(word.end||0)-Number(word.time||0));fraction=Math.max(0,Math.min(1,(at-word.time)/span))}return{index,fraction}}function build(record,
key){if(!record)return{lines:[],plain:"",instrumental:false,empty:true,for:key,duration:0};var synced=String(record.syncedLyrics||"");var plain=String(record.plainLyrics||"");if(synced.length>1e5)synced=synced.slice(0,
1e5);if(plain.length>2e4)plain=plain.slice(0,2e4);var lines=synced?parseSynced(synced):[];var duration=Number(record.duration)||0;if(lines.length)lines=finalizeLines(lines,duration);
if(lines.length>300)lines=lines.slice(0,300);var instrumental=record.instrumental===true;return{lines,plain:lines.length?"":plain,instrumental,empty:!lines.length&&!plain&&!instrumental,
for:key,duration}}function isRecord(value){if(!value||typeof value!=="object")return false;return typeof value.syncedLyrics==="string"&&value.syncedLyrics!==""||typeof value.plainLyrics==="string"&&value.plainLyrics!==""||value.instrumental===true}
if(typeof module!=="undefined"){module.exports={cleanTitle,cleanArtist,normalize,looseMatch,similarity,pickCandidate,titleVariants,artistVariants,queryPairs,splitTitleArtist,cacheKey,
parseSynced,activeLine,wordProgress,build,isRecord}}
