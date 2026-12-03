(() => {
  const A=globalThis.alimo, U=globalThis.alimoUI;
  if(U.active!=='capture')return;
  const modes=[['video','Vidéo'],['photo','Photo'],['barcode','Code-barres'],['ticket','Ticket'],['voice','Voix'],['manual','Saisie']];
  const sample='assets/groceries.jpg';
  const selectedZone=A.locations.includes(U.query.get('zone'))?U.query.get('zone'):'Frigo';
  let mode=modes.some(([id])=>id===U.query.get('mode'))?U.query.get('mode'):'video';
  let stream=null, media=null, source='', objectUrl='', videoTimer=null, scanTimer=null, detector=null, recording=false, protecting=false, lastFrame='', recorder=null, recorded='', started=0, items=[], tracks=[], capturedTitle='', focused='', nextPin=1, activeRun=0;
  const fromPurchase=U.query.get('from')==='purchase';
  const canvas=document.createElement('canvas');
  const scanCanvas=document.createElement('canvas');
  scanCanvas.width=96;scanCanvas.height=72;
  const pixels=scanCanvas.getContext('2d',{willReadFrequently:true});
  const cameraSource=()=>document.getElementById('capture-view');
  const nameItem = (name,amount,unit='pièces',box=null,chosen=true) => ({id:A.id(),pin:nextPin++,name,amount,unit,location:selectedZone,box,chosen,dateType:'',expiry:'',gtin:'',lotNumber:''});
  if(fromPurchase) items=A.state.pendingPurchase.map(row=>({...nameItem(row.name,row.amount,row.unit),purchaseId:row.id}));
  const valid = item => Boolean(item.name?.trim())&&Number.isFinite(item.amount)&&item.amount>0;
  function setStatus(message){const status=document.getElementById('capture-feedback');if(status)status.textContent=message;}
  function stopMedia(){
    activeRun++;
    clearInterval(videoTimer);clearInterval(scanTimer);recording=false;
    if(recorder&&recorder.state==='recording')recorder.stop();
    for(const track of stream?.getTracks()||[])track.stop();
    stream=null;
    if(media instanceof HTMLVideoElement){media.pause();media.srcObject=null;}
    if(objectUrl){URL.revokeObjectURL(objectUrl);objectUrl='';}
    media=null;
  }
  function previewImage(path){
    const image=new Image();
    image.alt='Aperçu de la capture';
    image.id='capture-view';
    image.src=path;
    image.addEventListener('load',drawPins,{once:true});
    document.getElementById('capture-surface').replaceChildren(image);
    media=image;
  }
  function openVideo(){
    const video=document.createElement('video');
    video.muted=true;video.playsInline=true;video.id='capture-view';
    video.setAttribute('aria-label','Aperçu de la caméra');
    document.getElementById('capture-surface').replaceChildren(video);
    media=video;
    return video;
  }
  function visibleBoxes(){
    if(source==='live'||source==='import-video')return tracks.filter(track=>track.visible);
    return items;
  }
  function drawPins(){
    const stage=document.getElementById('detected-layer');
    const rendered=cameraSource();
    if(!stage||!rendered||!stage.clientWidth||!stage.clientHeight)return;
    const iw=rendered.naturalWidth||rendered.videoWidth, ih=rendered.naturalHeight||rendered.videoHeight;
    if(!iw||!ih)return;
    const scale=Math.min(stage.clientWidth/iw,stage.clientHeight/ih);
    const ox=(stage.clientWidth-scale*iw)/2, oy=(stage.clientHeight-scale*ih)/2;
    stage.replaceChildren(...visibleBoxes().filter(item=>item.box&&item.showPin!==false).map(item=>{
      const box=document.createElement('span');box.className=`object-box${focused===item.id?' focused':''}`;
      const pin=document.createElement('span');pin.className='pin';pin.textContent=item.pin;box.append(pin);
      box.style.left=`${ox+item.box.x*iw*scale}px`;box.style.top=`${oy+item.box.y*ih*scale}px`;
      box.style.width=`${item.box.w*iw*scale}px`;box.style.height=`${item.box.h*ih*scale}px`;
      return box;
    }));
  }
  function updateReview(){
    const list=document.getElementById('reviews');
    list.innerHTML=items.map(item=>`<div class="row check-row${!valid(item)?' alert':''}"><input type="checkbox" aria-label="Sélectionner le repère ${item.pin}" data-capture-pick="${item.id}" ${item.chosen?'checked':''} ${valid(item)?'':'disabled'}><span class="row-copy"><b>${item.pin}. ${A.escape(item.name||'Aliment à identifier')}</b><small>${valid(item)?`${A.number(item.amount)} ${A.escape(item.unit)} · ${A.escape(item.location)}`:'Nom ou quantité à confirmer'}${item.expiry?` · ${item.dateType} ${A.showDate(item.expiry)}`:''}</small></span><button type="button" class="quiet-link" data-capture="edit" data-id="${item.id}" style="border:0;background:transparent" aria-label="Modifier le repère ${item.pin}">Modifier</button></div>`).join('');
    const count=items.filter(item=>item.chosen&&valid(item)).length;
    const action=document.getElementById('capture-commit');
    action.disabled=!count;
    action.textContent=count?`Ajouter ${count} article${count===1?'':'s'} à ma cuisine`:'Confirmer les articles sélectionnés';
    document.getElementById('capture-count').textContent=items.length?`Vérifier ${items.length} article${items.length===1?'':'s'}`:'À vérifier';
    const toolbar=document.querySelector('[data-capture-toolbar]');
    if(toolbar)toolbar.classList.toggle('has-review',items.length>0&&source!=='live'&&source!=='import-video');
    drawPins();
  }
  const control = (label,action,style='outline')=>`<button type="button" class="${style}" data-capture="${action}">${label}</button>`;
  function render(){
    const mediaModes=['video','photo','barcode','ticket'].includes(mode);
    const guide={video:'Filme les articles en passant lentement de l’un à l’autre.',photo:'Photographie tes courses, puis vérifie les repères.',barcode:'Vise un code-barres ou saisis ses chiffres.',ticket:'Importe un ticket comme référence. La transcription est à vérifier.',voice:'Dicte un aliment avec la dictée de ton clavier, puis relis la transcription.',manual:'Indique ce que tu as et où tu le ranges.'};
    const methods=`<div class="media-choices" role="group" aria-label="Mode d’ajout">${modes.map(([id,text])=>`<button type="button" data-capture-mode="${id}" aria-pressed="${mode===id}">${text}</button>`).join('')}</div>`;
    const pickFile=mediaModes?`<input type="file" hidden id="capture-file" accept="${mode==='video'?'video/*':'image/*'}">`:'';
    const surface=`<div class="capture-media" id="capture-preview"><div id="capture-surface"><div class="empty-media">${icon('scan')}<span>${mode==='video'?'Cadre les aliments à filmer':mode==='photo'?'Cadre les aliments à photographier':'Place ton média ici'}</span></div></div><div class="detected-layer" id="detected-layer" aria-hidden="true"></div></div>`;
    const barcode=mode==='barcode'?`<form class="form-grid" id="manual-barcode">${U.label('Code-barres',U.field('barcode','text','','pattern="[0-9]{8,14}" inputmode="numeric" maxlength="14" required'))}<button class="outline">Vérifier ce code</button></form><p class="minor">Lecture automatique selon le navigateur. Fiche de démonstration disponible.</p>`:'';
    const textEntry=['ticket','voice'].includes(mode)?`<form class="form-grid" id="capture-lines">${U.label(mode==='ticket'?'Articles du ticket, un par ligne':'Transcription à relire',`<textarea required name="lines" placeholder="Ex. 2 tomates"></textarea>`)}<button class="outline">Préparer les lignes</button></form>`:'';
    const camera=mediaModes?`<div class="capture-tools" data-capture-toolbar>${mode!=='ticket'?control('Ouvrir la caméra','camera'):''}${control('Importer un fichier','import')}${control('Essayer avec un exemple','sample')}${control('Ajouter un repère','manual')}${control('Recommencer','restart')}</div>`:`<div class="capture-tools">${control('Ajouter un aliment','manual','filled')}${control('Essayer avec un exemple','sample')}</div>`;
    U.root.innerHTML=U.frame({label:'Capture',back:'kitchen',body:`${U.title('Ajouter des courses',guide[mode])}${methods}${pickFile}${mediaModes?surface:''}${camera}<div id="capture-run"></div>${barcode}${textEntry}<p class="minor capture-tip" id="capture-feedback" role="status" aria-live="polite"></p><h2 class="group-title" id="capture-count">À vérifier</h2><div class="row-list review-list" id="reviews"></div>`,actions:'<button type="button" class="filled" id="capture-commit" data-capture="commit" disabled>Confirmer les articles sélectionnés</button>'});
    updateReview();
  }
  function simulate(){
    stopMedia(); source='sample'; nextPin=1;
    if(mode==='barcode'){location.href=U.url('product');return;}
    capturedTitle='Exemple de capture';
    const examples=[nameItem('Tomates en grappe',4,'pièces',{x:.19,y:.38,w:.28,h:.35}),nameItem('Œufs',6,'pièces',{x:.48,y:.51,w:.24,h:.30}),nameItem('Pain',null,'pièces',{x:.52,y:.84,w:.43,h:.15},false)];
    if(['video','photo','ticket'].includes(mode))previewImage(sample);
    if(mode!=='video'){
      items=examples;updateReview();setStatus(`${capturedTitle} · vérifie la quantité du pain.`);return;
    }
    items=[];focused='';updateReview();
    let frame=0;
    const observations=[[0],[0,1],[0,1,2],[0,1],[1,2],[0,1,2]];
    setStatus('Démo vidéo · Suivi des mêmes repères pendant le balayage.');
    videoTimer=setInterval(()=>{
      for(const index of observations[frame]) if(!items.includes(examples[index]))items.push(examples[index]);
      focused=examples[observations[frame].at(-1)].id;
      updateReview();frame++;
      if(frame===observations.length){clearInterval(videoTimer);focused='';updateReview();setStatus('Fin de la démo : trois articles distincts, même après un second passage.');}
    },470);
  }
  function snapshot(input){
    const width=input.videoWidth||input.naturalWidth;
    const height=input.videoHeight||input.naturalHeight;
    if(!width||!height)return '';
    const ratio=Math.min(1,850/Math.max(width,height));
    canvas.width=Math.round(width*ratio);canvas.height=Math.round(height*ratio);
    canvas.getContext('2d').drawImage(input,0,0,canvas.width,canvas.height);
    return canvas.toDataURL('image/jpeg',.78);
  }
  function redBoxes(input){
    if(!input||!(input.videoWidth||input.naturalWidth))return [];
    pixels.drawImage(input,0,0,96,72);
    const {data}=pixels.getImageData(0,0,96,72);
    const grid=new Uint8Array(96*72);
    for(let i=0;i<grid.length;i++){
      const [r,g,b]=data.subarray(i*4,i*4+3);
      if(r>100&&r>g*1.38&&r>b*1.3&&r-g>30)grid[i]=1;
    }
    const results=[];
    for(let start=0;start<grid.length;start++){
      if(grid[start]!==1)continue;
      const pending=[start];grid[start]=2;
      let xMin=95,xMax=0,yMin=71,yMax=0;
      for(let index=0;index<pending.length;index++){
        const point=pending[index],x=point%96,y=Math.floor(point/96);
        xMin=Math.min(xMin,x);xMax=Math.max(xMax,x);yMin=Math.min(yMin,y);yMax=Math.max(yMax,y);
        for(const candidate of [x>0?point-1:-1,x<95?point+1:-1,y>0?point-96:-1,y<71?point+96:-1]){
          if(candidate>=0&&grid[candidate]===1){grid[candidate]=2;pending.push(candidate);}
        }
      }
      if(pending.length>=26&&xMax-xMin>=3&&yMax-yMin>=3) results.push({x:xMin/96,y:yMin/72,w:(xMax-xMin+1)/96,h:(yMax-yMin+1)/72});
    }
    return results.sort((a,b)=>b.w*b.h-a.w*a.h).slice(0,8);
  }
  const centerDistance=(a,b)=>Math.hypot(a.x+a.w/2-b.x-b.w/2,a.y+a.h/2-b.y-b.h/2);
  function track(input){
    const now=performance.now();
    for(const item of tracks)item.visible=false;
    for(const box of redBoxes(input)){
      const candidates=tracks.filter(item=>!item.visible&&now-item.at<1400&&centerDistance(item.box,box)<.14).sort((a,b)=>centerDistance(a.box,box)-centerDistance(b.box,box));
      const found=candidates[0];
      if(found){Object.assign(found,{box,at:now,visible:true});}
      else if(tracks.length<24){tracks.push({...nameItem('',null,'pièces',box,false),at:now,visible:true});}
    }
    drawPins();
    document.getElementById('capture-count').textContent=`${tracks.length} repère${tracks.length===1?'':'s'} à examiner`;
  }
  function reviewPhoto(input){
    const image=snapshot(input);
    if(!image)return;
    const detected=redBoxes(input);
    stopMedia();source='review';lastFrame=image;previewImage(image);
    items=detected.map(box=>nameItem('',null,'pièces',box,false));
    updateReview();
    setStatus(detected.length?'Repères visuels repérés localement. Indique l’aliment pour confirmer chaque zone.':'Aucun repère visuel trouvé. Touche la photo ou ajoute un aliment manuellement.');
  }
  function finishVideo(){
    const image=snapshot(media)||lastFrame;
    for(const item of tracks)item.showPin=item.visible;
    items=[...tracks];
    stopMedia();source='review';
    if(image){lastFrame=image;previewImage(image);}
    document.getElementById('capture-run').innerHTML='';
    updateReview();
    setStatus(items.length?'Analyse terminée. Les repères sont indicatifs : identifie, corrige ou ignore-les avant l’ajout.':'Aucun repère détecté. Ajoute les éléments que tu vois.');
  }
  async function tryBarcode(input){
    if(!('BarcodeDetector' in globalThis)){setStatus('Lecture native indisponible ici. Saisis les chiffres ou ouvre la fiche d’exemple.');return;}
    if(protecting)return;
    protecting=true;
    try{
      detector??=new BarcodeDetector();
      const found=await detector.detect(input);
      if(found.length&&mode==='barcode'&&/^\d{8,14}$/.test(found[0].rawValue)){document.querySelector('[name=barcode]').value=found[0].rawValue;setStatus('Code lu. Vérifie-le puis confirme la saisie.');}
      else setStatus('Vise le code-barres ou saisis les chiffres visibles.');
    }catch{setStatus('Code illisible ici. Saisis les chiffres visibles.');}finally{protecting=false;}
  }
  async function camera(){
    stopMedia();
    if(!navigator.mediaDevices?.getUserMedia){setStatus('Caméra indisponible dans cet aperçu. Importe un fichier ou essaie l’exemple.');return;}
    setStatus('Attente de l’autorisation caméra…');
    const run=activeRun;
    try{
      const granted=await navigator.mediaDevices.getUserMedia({video:{facingMode:{ideal:'environment'}},audio:false});
      if(run!==activeRun){for(const track of granted.getTracks())track.stop();return;}
      stream=granted;
      source='live';items=[];tracks=[];nextPin=1;updateReview();
      const screen=openVideo();screen.srcObject=stream;await screen.play();
      const command=mode==='video'?control('Démarrer la vidéo','record','filled'):mode==='photo'?control('Prendre la photo','shoot','filled'):control('Lire le code-barres','read-code','filled');
      document.getElementById('capture-run').innerHTML=`<div class="capture-tools">${command}${control('Fermer la caméra','stop')}</div>`;
      setStatus(mode==='video'?'Caméra prête. La détection locale suit des zones rouges à confirmer.':'Caméra prête.');
    }catch{stopMedia();setStatus('Accès à la caméra indisponible ou refusé. Essaie un fichier ou l’exemple.');}
  }
  function startRecording(){
    if(!stream||!(media instanceof HTMLVideoElement)||recording)return;
    tracks=[];items=[];nextPin=1;recording=true;started=performance.now();const run=activeRun;
    if('MediaRecorder' in globalThis){
      try{const chunks=[];recorder=new MediaRecorder(stream);recorder.addEventListener('dataavailable',event=>{if(event.data.size)chunks.push(event.data);});recorder.addEventListener('stop',()=>{if(recorded) URL.revokeObjectURL(recorded);if(chunks.length)recorded=URL.createObjectURL(new Blob(chunks,{type:recorder.mimeType||'video/webm'}));});recorder.start(750);}catch{recorder=null;}
    }
    document.getElementById('capture-run').innerHTML=`<div class="capture-tools">${control('Terminer et vérifier','finish','filled')}</div>`;
    scanTimer=setInterval(()=>{if(run!==activeRun)return;track(media);const seconds=Math.floor((performance.now()-started)/1000);setStatus(`Analyse locale · ${seconds} s · zones rouges provisoires`);if(seconds>=20)finishVideo();},220);
  }
  async function loadFile(file){
    if(!file)return;
    if(file.size>80*1024*1024){setStatus('Choisis un fichier de moins de 80 Mo.');return;}
    stopMedia();items=[];tracks=[];nextPin=1;updateReview();
    objectUrl=URL.createObjectURL(file);
    if(mode==='video'){
      source='import-video';const video=openVideo();video.src=objectUrl;video.controls=true;
      video.addEventListener('error',()=>setStatus('Ce format vidéo ne peut pas être lu ici.'),{once:true});
      video.addEventListener('ended',finishVideo,{once:true});
      document.getElementById('capture-run').innerHTML=`<div class="capture-tools">${control('Terminer et vérifier','finish','filled')}</div>`;
      scanTimer=setInterval(()=>{if(!video.paused){track(video);if(video.currentTime>=20)finishVideo();}},240);
      try{await video.play();}catch{setStatus('Démarre la lecture pour lancer le repérage.');}
    }else{
      source=mode==='ticket'?'ticket':'import-photo';previewImage(objectUrl);
      media.addEventListener('error',()=>setStatus('Ce format d’image ne peut pas être lu ici.'),{once:true});
      media.addEventListener('load',()=>{if(mode==='barcode')tryBarcode(media);else if(mode==='ticket')setStatus('Ticket affiché. Saisis ses lignes dans la zone de transcription.');else reviewPhoto(media);},{once:true});
    }
  }
  function manual(existing=null,box=null){
    focused=existing?.id||'';drawPins();
    U.editLot(existing?{...existing,id:undefined}:{name:'',amount:1,unit:'pièces',location:selectedZone},clean=>{
      if(existing)Object.assign(existing,clean,{chosen:true});
      else items.push({...nameItem(clean.name,clean.amount,clean.unit,box),...clean});
      updateReview();
    });
  }
  function barcodeForm(code){
    if(!/^\d{8,14}$/.test(code)){setStatus('Renseigne de 8 à 14 chiffres.');return;}
    if(code==='2000000000015'){location.href=U.url('product');return;}
    U.editLot({name:'',amount:1,unit:'paquets',location:selectedZone,gtin:code},clean=>{items.push({...nameItem(clean.name,clean.amount,clean.unit),...clean});updateReview();});
    setStatus('Code conservé. Renseigne le nom affiché sur l’emballage.');
  }
  render();
  if(fromPurchase&&items.length) setStatus('Achats préremplis. Vérifie les quantités et le rangement avant de les ajouter.');
  window.addEventListener('pagehide',()=>{stopMedia();if(recorded)URL.revokeObjectURL(recorded);});
  window.addEventListener('resize',drawPins);
  document.addEventListener('click',event=>{
    const tab=event.target.closest('[data-capture-mode]');
    if(tab){stopMedia();mode=tab.dataset.captureMode;items=[];tracks=[];nextPin=1;source='';render();return;}
    const clicked=event.target.closest('[data-capture]');
    if(!clicked){
      const image=event.target.closest('#capture-preview img');
      if(image&&source==='review'&&mode==='photo'){
        const bounds=image.getBoundingClientRect();const w=image.naturalWidth,h=image.naturalHeight;
        const scale=Math.min(bounds.width/w,bounds.height/h);
        const x=(event.clientX-bounds.left-(bounds.width-w*scale)/2)/(w*scale);
        const y=(event.clientY-bounds.top-(bounds.height-h*scale)/2)/(h*scale);
        if(x>=0&&x<=1&&y>=0&&y<=1) manual(null,{x:Math.min(.88,Math.max(0,x-.06)),y:Math.min(.88,Math.max(0,y-.06)),w:.12,h:.12});
      }
      return;
    }
    const action=clicked.dataset.capture;
    if(action==='sample')simulate();
    if(action==='camera')camera();
    if(action==='import')document.getElementById('capture-file')?.click();
    if(action==='restart'){stopMedia();source='';items=[];tracks=[];nextPin=1;render();}
    if(action==='manual')manual();
    if(action==='edit')manual(items.find(item=>item.id===clicked.dataset.id));
    if(action==='shoot')reviewPhoto(media);
    if(action==='record')startRecording();
    if(action==='finish')finishVideo();
    if(action==='read-code')tryBarcode(media);
    if(action==='stop'){stopMedia();render();setStatus('Caméra fermée.');}
    if(action==='commit'){
      const selected=items.filter(item=>item.chosen&&valid(item));
      if(!selected.length)return;
      clicked.disabled=true;
      A.addLots(selected.map(({name,amount,unit,location,dateType,expiry,lotNumber,gtin,purchaseId})=>({name,amount,unit,location,dateType,expiry,lotNumber,gtin,purchaseId})),{fromPurchase});
      location.href=U.url('kitchen',{zone:selected[0].location});
    }
  });
  document.addEventListener('change',event=>{
    if(event.target.id==='capture-file')loadFile(event.target.files[0]);
    const picked=event.target.dataset.capturePick;
    if(picked){items.find(item=>item.id===picked).chosen=event.target.checked;updateReview();document.querySelector(`[data-capture-pick="${CSS.escape(picked)}"]`)?.focus();}
  });
  document.addEventListener('submit',event=>{
    if(event.target.id==='manual-barcode'){
      event.preventDefault();barcodeForm(new FormData(event.target).get('barcode'));
    }
    if(event.target.id==='capture-lines'){
      event.preventDefault();
      const lines=new FormData(event.target).get('lines').split(/\n+/).map(line=>line.trim()).filter(Boolean).slice(0,30);
      items=lines.map(line=>{const parts=line.match(/^(\d+(?:[,.]\d+)?)\s+(.+)$/);return parts?nameItem(parts[2],Number(parts[1].replace(',','.'))):nameItem(line,null,'pièces',null,false);});
      updateReview();setStatus('Lignes préparées. Corrige les quantités avant d’ajouter.');
    }
  });
})();
