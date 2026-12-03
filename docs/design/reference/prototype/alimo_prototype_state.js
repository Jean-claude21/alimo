(() => {
  const key = 'alimo-prototype-v1';
  const locations = ['Frigo', 'Placard', 'Congélateur'];
  const amountUnits = ['pièces', 'g', 'kg', 'mL', 'L', 'pots', 'portions', 'paquets', 'bouteilles'];
  const id = () => (globalThis.crypto?.randomUUID?.() || `${Date.now()}-${Math.random().toString(36).slice(2, 11)}`);
  const date = (offset = 0) => {
    const now = new Date();
    now.setDate(now.getDate() + offset);
    return `${now.getFullYear()}-${String(now.getMonth()+1).padStart(2,'0')}-${String(now.getDate()).padStart(2,'0')}`;
  };
  const showDate = value => value ? new Date(`${value}T12:00:00`).toLocaleDateString('fr-FR') : 'Non renseignée';
  const number = value => new Intl.NumberFormat('fr-FR', {maximumFractionDigits:2}).format(value);
  const euro = value => new Intl.NumberFormat('fr-FR', {style:'currency',currency:'EUR'}).format(value / 100);
  const escape = value => String(value ?? '').replace(/[&<>"']/g, sign=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[sign]));
  function defaults() {
    const lot = (id,name,amount,unit,location,extra={}) => ({id,name,amount,unit,location,added:date(-1),dateType:'',expiry:'',entries:[],...extra});
    return {
      lots:[lot('tomates','Tomates en grappe',2,'pièces','Frigo',{priority:true}),lot('oeufs','Œufs',6,'pièces','Frigo',{dateType:'DDM',expiry:date(2)}),lot('pates','Pâtes',350,'g','Placard'),lot('reste','Pâtes aux tomates',1,'portions','Frigo'),lot('riz','Riz',500,'g','Placard'),lot('petits-pois','Petits pois',300,'g','Congélateur'),lot('huile','Huile d’olive',250,'mL','Placard')],
      shopping:[{id:'course-tomates',name:'Tomates en grappe',amount:500,unit:'g',cents:350,done:false},{id:'course-oeufs',name:'Œufs',amount:6,unit:'pièces',cents:310,done:false},{id:'course-basilic',name:'Basilic',amount:1,unit:'paquets',cents:200,done:false}],
      plans:[{id:'plan-1',day:date(),recipe:'pasta',portions:2},{id:'plan-2',day:date(1),recipe:'shakshuka',portions:2}],
      meals:[], members:[{name:'Moi',role:'Organisateur'},{name:'Camille',role:'Membre de démonstration'}], learned:[], pendingPurchase:[],
      budget:4000, spent:2450, preferences:{days:2, dateAlerts:true, official:true, hour:'18:00', notifications:false}, delivered:{},
    };
  }
  let state = defaults();
  let persistent = true;
  try {
    const stored = JSON.parse(localStorage.getItem(key) || 'null');
    if (stored?.lots && stored?.shopping && stored?.preferences) state = {...state,...stored,preferences:{...state.preferences,...stored.preferences}};
    localStorage.setItem(key, JSON.stringify(state));
  } catch { persistent = false; }
  const mutate = change => {
    change(state);
    try { localStorage.setItem(key,JSON.stringify(state)); } catch { persistent=false; }
  };
  const recipes = {
    pasta:{name:'Pâtes aux tomates',minutes:20,photo:'assets/tomato-pasta-b.jpg',ingredients:[['pates',160],['tomates',2],['huile',15]],steps:['Fais cuire les pâtes.','Fais revenir les tomates avec un filet d’huile.','Ajoute les pâtes égouttées.','Mélange et sers.'],energy:410},
    shakshuka:{name:'Chakchouka',minutes:20,photo:'assets/dinner-alt.jpg',ingredients:[['tomates',2],['oeufs',2],['huile',10]],steps:['Prépare les tomates.','Fais revenir les tomates dans un filet d’huile.','Casse les œufs dans la sauce.','Poursuis la cuisson, puis sers.'],energy:310},
  };
  const events = {achat:'Ajout',ouverture:'Ouverture',congelation:'Congélation',decongelation:'Décongélation',consommation:'Consommation',perte:'Perte',correction:'Correction',rangement:'Déplacement'};
  function addLots(values, {fromPurchase=false}={}) {
    const records = values.map(value=>({id:id(),dateType:'',expiry:'',datePrecision:'day',lotNumber:'',gtin:'',...value,added:date(),entries:[{type:'achat',date:date()}]}));
    mutate(data=>{
      data.lots.unshift(...records);
      if(fromPurchase) data.pendingPurchase=data.pendingPurchase.filter(item=>!values.some(value=>value.purchaseId===item.id));
    });
    return records;
  }
  function saveLot(lotId, values) {
    mutate(data=>{
      const lot=data.lots.find(entry=>entry.id===lotId);
      if (!lot) return;
      const entryType=lot.location!==values.location?'rangement':'correction';
      Object.assign(lot,values);
      lot.entries.push({type:entryType,date:date()});
    });
  }
  function logLot(lotId,{type,day,quantity,location}) {
    const lot=state.lots.find(entry=>entry.id===lotId);
    if (!lot || !Number.isFinite(quantity) || quantity<=0 || quantity>lot.amount || !events[type] || !day) return false;
    mutate(data=>{
      lot.entries.push({type,date:day,quantity});
      if (type==='consommation'||type==='perte') lot.amount-=quantity;
      if (type==='congelation') lot.location='Congélateur';
      if (type==='decongelation') lot.location='Frigo';
      if (type==='rangement' && locations.includes(location)) lot.location=location;
    });
    return true;
  }
  function dateAlerts() {
    if(!state.preferences.dateAlerts) return [];
    return state.lots.filter(lot=>lot.amount>0 && lot.expiry && lot.dateType && lot.expiry<=date(state.preferences.days)).sort((a,b)=>a.expiry.localeCompare(b.expiry));
  }
  function nutritionForMeals() {
    return {count:state.meals.length,energy:state.meals.reduce((sum,meal)=>sum+(recipes[meal.recipe]?.energy || 0)*meal.portions,0)};
  }
  globalThis.alimo = {state,mutate,id,date,showDate,number,euro,escape,locations,amountUnits,events,recipes,addLots,saveLot,logLot,dateAlerts,nutritionForMeals,get persistent(){return persistent;}};
})();
