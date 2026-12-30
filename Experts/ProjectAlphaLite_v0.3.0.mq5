//+------------------------------------------------------------------+
//| ProjectAlphaLite_v0.3.0.mq5                                      |
//| Project Alpha Lite v0.3.0 - H4 Regime, Smart Exits & Speed       |
//| EMA + RSI + ADX + ATR + H4 Regime + Vol Shock + Smart BE/Trail + Risk Engine |
//+------------------------------------------------------------------+
#property strict
#property version "3.000"

#include <Trade/Trade.mqh>

CTrade Trade;

//------------------------- GENERAL ----------------------------------
#define EA_NAME "Project Alpha Lite"

input group "Core"
input ulong  InpMagicNumber          = 20250919;
input bool   InpAllowBuy             = true;
input bool   InpAllowSell            = true;
input double InpLots                 = 0.01; // Used only if InpUseRiskSizing = false
input bool   InpUseRiskSizing        = true;
input double InpRiskPercent          = 0.50; // Initial position risk (% of equity)
input double InpMaxCombinedRiskPercent = 1.00; // Max combined open-position risk (% of equity)
input double InpEstCommissionPerLot  = 0.00; // Estimated round-turn commission per 1.0 lot (account currency)
input int    InpCostBufferPoints     = 2;    // Extra slippage/cost buffer in points for risk sizing

input group "Position Control"
input int    InpMaxOpenPositions     = 2;
input int    InpMinMinutesBetweenTrades = 60;
input bool   InpProgressiveEntries   = true;
input bool   InpAddOnlyWhenProtected = true; // Only pyramid once existing trades are at BE or better
input double InpMinAddATR            = 0.50;
input double InpMaxTotalLots         = 0.00; // Optional hard lot cap across open positions (0 = risk-cap only)

input group "Trend / Momentum"
input int    InpFastEMAPeriod        = 20;
input int    InpSlowEMAPeriod        = 50;
input int    InpRSIPeriod             = 14;
input double InpRSIBuyLevel          = 55.0;
input double InpRSISellLevel         = 45.0;
input bool   InpUseADXFilter         = true;
input int    InpADXPeriod            = 14;
input double InpMinADX               = 20.0;
input bool   InpUsePullback          = true;
input int    InpPullbackLookback     = 3;
input double InpPullbackATRDistance  = 0.80;
input bool   InpUseRSIExtremeGuard   = true;
input double InpMaxBuyRSI            = 75.0;
input double InpMinSellRSI           = 25.0;
input bool   InpUseMomentumEntry     = true;
input double InpMomentumMinADX       = 25.0;
input double InpMomentumBuyRSI       = 60.0;
input double InpMomentumSellRSI      = 40.0;
input bool   InpMomentumCandleConfirm = true;

input group "Market Regime (H4 Filter & Volatility Shock)"
input bool            InpUseRegimeFilter    = true;
input ENUM_TIMEFRAMES InpRegimeTimeframe    = PERIOD_H4;
input int             InpRegimeFastEMA      = 20;
input int             InpRegimeSlowEMA      = 50;
input int             InpRegimeADXPeriod    = 14;
input double          InpRegimeMinADX       = 18.0; // Skip flat/choppy higher-timeframe ranges
input bool            InpUseVolShockGuard   = true;
input int             InpVolShockLookback   = 20;   // Bars for baseline average ATR
input double          InpMaxATRSpikeRatio   = 2.20; // Block entries when ATR > 2.2x avg ATR

input group "Volatility / Stops"
input bool   InpUseATRStops          = true;
input int    InpATRPeriod             = 14;
input double InpATR_SL_Multiplier    = 1.20;
input double InpATR_TP_Multiplier    = 2.00;
input int    InpFixedSLPoints        = 200;
input int    InpFixedTPPoints        = 400;
input int    InpMinSLPoints           = 50;   // 5 pips on 5-digit EURUSD
input int    InpMinTPPoints           = 100;  // 10 pips on 5-digit EURUSD
input double InpMinRewardRisk         = 1.80;
input double InpMinTPToSpread         = 3.00;
input long   InpMaxSpreadPoints      = 20;
input bool   InpUseMinATRFilter      = false;
input int    InpMinATRPoints         = 50;   // Minimum ATR in points when filter enabled

input group "Exit Management"
input bool   InpUseOppositeSignalExit = true;
input bool   InpOppositeExitSkipProtected = true; // Keep BE/trailed runners on opposite signal
input bool   InpUseTimeExit           = true;
input bool   InpTimeExitOnlyIfStagnant = true; // Close stale unprotected trades; let BE/trailed runners ride
input int    InpMaxTradeMinutes       = 720;  // 720m = 12 bars on H1 (test 360/720/1440)
input bool   InpUseBreakEven          = true;
input double InpBreakEvenAtR          = 1.00;
input double InpBreakEvenOffsetPoints = 2.0;
input bool   InpUseTrailingStop       = true;
input double InpTrailStartR           = 1.50;
input double InpTrailATRMultiplier    = 1.00;
input int    InpTrailMinStepPoints    = 5;
input bool   InpTrailOncePerBar       = true;

input group "Protection"
input bool   InpUseDailyLossLimit     = true;
input double InpMaxDailyLossPercent  = 3.0;
input bool   InpUseConsecutiveLossLimit = true;
input int    InpMaxConsecutiveLosses = 3;
input bool   InpCloseOnDailyLimit    = true;

input group "Session Filter"
input bool   InpUseSessionFilter     = true;
input int    InpSessionStartHour     = 10;   // Broker server hour (0-23, inclusive)
input int    InpSessionEndHour       = 18;   // Broker server hour (0-23, exclusive)

input group "News Filter (Live / Demo)"
input bool   InpUseNewsFilter        = true;
input int    InpNewsMinutesBefore    = 30;
input int    InpNewsMinutesAfter     = 30;
input bool   InpNewsHighImpactOnly   = true; // false = also block Moderate impact
input bool   InpUseTesterNewsCSV     = false; // Optional: load MQL5\Files\<csv> in Strategy Tester
input string InpTesterNewsCSVFile    = "news_eurusd.csv"; // Format: YYYY.MM.DD HH:MM,CURRENCY,IMPACT,TITLE

input group "Display / Debug"
input bool   InpShowDashboard        = true;
input bool   InpDebugMode            = true;

//------------------------- INDICATORS -------------------------------
int hFastEMA       = INVALID_HANDLE;
int hSlowEMA       = INVALID_HANDLE;
int hRSI           = INVALID_HANDLE;
int hADX           = INVALID_HANDLE;
int hATR           = INVALID_HANDLE;
int hRegimeFastEMA = INVALID_HANDLE;
int hRegimeSlowEMA = INVALID_HANDLE;
int hRegimeADX     = INVALID_HANDLE;

double FastEMA[], SlowEMA[], RSI[], ADX[], ATR[];
double RegimeFastEMA[], RegimeSlowEMA[], RegimeADX[];
datetime LastBarTime = 0;
datetime LastEntryTime = 0;
datetime LastEntryBarTime = 0;
double LastEntryPrice = 0.0;
datetime LastTrailBar = 0;

// session counters
int SessionClosed=0, SessionWins=0, SessionLosses=0, ConsecutiveLosses=0;
double SessionNet=0.0;
datetime DayStart=0;
double DailyStartEquity=0.0;
bool DailyLossLocked=false;
bool LastDailyLockState=false;
bool LastConsecutiveLockState=false;
bool ProtectionStateInitialized=false;
bool LastSessionLockState=false;
bool SessionStateInitialized=false;
bool LastNewsLockState=false;
bool NewsStateInitialized=false;
datetime LastNewsCheckTime=0;
bool CachedNewsOK=true;
string CachedNewsEvent="";
string LastRejectionReason="NONE";

struct ClosedPositionResult
{
   long identifier;
   double net;
   datetime lastClose;
};

struct PositionRiskMeta
{
   long   positionId;
   double initialSL;
   double initialRiskPrice;
   double initialRiskMoney;
};

PositionRiskMeta PositionMetas[];

double CachedTodayNet=0.0;
bool TodayNetDirty=true;

struct CsvNewsItem
{
   datetime time;
   string   currency;
   int      importance; // 2=Moderate, 3=High
   string   title;
};

CsvNewsItem TesterNews[];

//------------------------- HELPERS ----------------------------------
string Money(double v) { return DoubleToString(v,2); }

void RecordRejection(string reason)
{
   LastRejectionReason=reason;
   if(InpDebugMode)
      Print("[",EA_NAME,"] TRADE REJECTED | ",reason);
}

void RecordAcceptance(string detail)
{
   LastRejectionReason="ACCEPTED ("+detail+")";
   if(InpDebugMode)
      Print("[",EA_NAME,"] TRADE ACCEPTED | ",detail);
}

string GVPrefix()
{
   long login=(long)AccountInfoInteger(ACCOUNT_LOGIN);
   string mode=MQLInfoInteger(MQL_TESTER)?"T":"L";
   return "PAL24_"+mode+"_"+IntegerToString(login)+"_"+IntegerToString((long)InpMagicNumber)+"_"+_Symbol+"_";
}

double PointValue()
{
   return SymbolInfoDouble(_Symbol,SYMBOL_POINT);
}

int DigitsValue()
{
   return (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
}

double NormalizePrice(double p)
{
   return NormalizeDouble(p,DigitsValue());
}

long SpreadPoints()
{
   return SymbolInfoInteger(_Symbol,SYMBOL_SPREAD);
}

int CountPositions()
{
   int count=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      count++;
   }
   return count;
}

int CountPositionsType(ENUM_POSITION_TYPE type)
{
   int count=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)!=type) continue;
      count++;
   }
   return count;
}

double TotalOpenLots()
{
   double lots=0.0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      lots+=PositionGetDouble(POSITION_VOLUME);
   }
   return lots;
}

bool ExposureOK(double newVolume)
{
   if(InpMaxTotalLots<=0.0) return true;
   double projected=TotalOpenLots()+newVolume;
   if(projected>InpMaxTotalLots+1e-8)
   {
      if(InpDebugMode)
         Print("[",EA_NAME,"] Exposure blocked: ",DoubleToString(projected,2),
               " > ",DoubleToString(InpMaxTotalLots,2));
      return false;
   }
   return true;
}

double MinStopDistance()
{
   double point=PointValue();
   long stops=(long)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   long freeze=(long)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL);
   long level=MathMax(stops,freeze);
   return (double)level*point;
}

double SafeStopDistance(double wanted)
{
   double minimum=MinStopDistance();
   double point=PointValue();
   // For an already-open position, broker distance is measured from the
   // current closing price (Bid for BUY, Ask for SELL).
   return MathMax(wanted,minimum+point);
}

double SafeEntryDistance(double wanted)
{
   // For a market order, the protective level is measured from the
   // opposite-side closing price. The spread therefore has to be
   // included in the entry distance.
   double point=PointValue();
   double spread=(SymbolInfoDouble(_Symbol,SYMBOL_ASK)-SymbolInfoDouble(_Symbol,SYMBOL_BID));
   return MathMax(wanted,MinStopDistance()+spread+point);
}

double MinSLDistance()
{
   return MathMax((double)InpMinSLPoints*PointValue(),SafeEntryDistance(0.0));
}

double MinTPDistance()
{
   return MathMax((double)InpMinTPPoints*PointValue(),SafeEntryDistance(0.0));
}

double BuildSLDistance(double atr)
{
   double wanted=InpFixedSLPoints*PointValue();
   if(InpUseATRStops && atr>0) wanted=atr*InpATR_SL_Multiplier;
   return MathMax(wanted,MinSLDistance());
}

double BuildTPDistance(double atr,double slDist)
{
   double wanted=InpFixedTPPoints*PointValue();
   if(InpUseATRStops && atr>0) wanted=atr*InpATR_TP_Multiplier;

   double spread=SymbolInfoDouble(_Symbol,SYMBOL_ASK)-SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double spreadFloor=spread*InpMinTPToSpread;
   double rrFloor=slDist*InpMinRewardRisk;

   wanted=MathMax(wanted,MinTPDistance());
   wanted=MathMax(wanted,spreadFloor);
   wanted=MathMax(wanted,rrFloor);
   return SafeEntryDistance(wanted);
}

bool SpreadOK()
{
   long s=SpreadPoints();
   if(s>InpMaxSpreadPoints)
   {
      if(InpDebugMode)
         Print("[",EA_NAME,"] Spread blocked: ",s," > ",InpMaxSpreadPoints);
      return false;
   }
   return true;
}

bool GetLatestOpenEntry(datetime &entryTime,double &entryPrice)
{
   entryTime=0;
   entryPrice=0.0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      datetime t=(datetime)PositionGetInteger(POSITION_TIME);
      if(t>entryTime)
      {
         entryTime=t;
         entryPrice=PositionGetDouble(POSITION_PRICE_OPEN);
      }
   }
   return entryTime>0;
}

datetime GetLatestHistoryEntryTime()
{
   datetime from=TimeCurrent()-86400*30;
   datetime to=TimeCurrent();
   if(!HistorySelect(from,to)) return 0;

   datetime latest=0;
   int n=HistoryDealsTotal();
   for(int i=n-1;i>=0;i--)
   {
      ulong d=HistoryDealGetTicket(i);
      if(d==0) continue;
      if(HistoryDealGetString(d,DEAL_SYMBOL)!=_Symbol) continue;
      if((ulong)HistoryDealGetInteger(d,DEAL_MAGIC)!=InpMagicNumber) continue;

      ENUM_DEAL_ENTRY e=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(d,DEAL_ENTRY);
      if(e==DEAL_ENTRY_IN || e==DEAL_ENTRY_INOUT)
      {
         datetime t=(datetime)HistoryDealGetInteger(d,DEAL_TIME);
         if(t>latest) latest=t;
      }
   }
   return latest;
}

bool SpacingOK()
{
   if(InpMinMinutesBetweenTrades<=0) return true;
   datetime latest=LastEntryTime;
   datetime openTime=0; double openPrice=0.0;
   if(GetLatestOpenEntry(openTime,openPrice) && openTime>latest)
      latest=openTime;
   if(latest==0) return true;
   return (TimeCurrent()-latest >= InpMinMinutesBetweenTrades*60);
}

bool NewBar()
{
   datetime t=iTime(_Symbol,_Period,0);
   if(t==0) return false;
   if(t!=LastBarTime)
   {
      LastBarTime=t;
      return true;
   }
   return false;
}

bool ReadIndicators()
{
   int emaCount=5;
   if(InpUsePullback)
      emaCount=(int)MathMax(5,InpPullbackLookback+3);

   int atrCount=5;
   if(InpUseVolShockGuard)
      atrCount=(int)MathMax(5,InpVolShockLookback+2);

   bool needADX=(InpUseADXFilter || InpUseMomentumEntry);
   bool needATR=(InpUseATRStops || InpProgressiveEntries || InpUseTrailingStop ||
                 InpUsePullback || InpUseMinATRFilter || InpUseVolShockGuard);

   if(BarsCalculated(hFastEMA)<emaCount) return false;
   if(BarsCalculated(hSlowEMA)<5) return false;
   if(BarsCalculated(hRSI)<5) return false;
   if(needADX && BarsCalculated(hADX)<5) return false;
   if(needATR && BarsCalculated(hATR)<atrCount) return false;

   if(InpUseRegimeFilter)
   {
      if(BarsCalculated(hRegimeFastEMA)<3) return false;
      if(BarsCalculated(hRegimeSlowEMA)<3) return false;
      if(BarsCalculated(hRegimeADX)<3) return false;
   }

   if(ArrayResize(FastEMA,emaCount)<emaCount) return false;
   if(ArrayResize(SlowEMA,5)<5) return false;
   if(ArrayResize(RSI,5)<5) return false;
   if(ArrayResize(ADX,5)<5) return false;
   if(ArrayResize(ATR,atrCount)<atrCount) return false;

   if(CopyBuffer(hFastEMA,0,0,emaCount,FastEMA)<emaCount) return false;
   if(CopyBuffer(hSlowEMA,0,0,5,SlowEMA)<5) return false;
   if(CopyBuffer(hRSI,0,0,5,RSI)<5) return false;
   if(needADX && CopyBuffer(hADX,0,0,5,ADX)<5) return false;
   if(needATR && CopyBuffer(hATR,0,0,atrCount,ATR)<atrCount) return false;

   if(InpUseRegimeFilter)
   {
      if(ArrayResize(RegimeFastEMA,3)<3) return false;
      if(ArrayResize(RegimeSlowEMA,3)<3) return false;
      if(ArrayResize(RegimeADX,3)<3) return false;
      if(CopyBuffer(hRegimeFastEMA,0,0,3,RegimeFastEMA)<3) return false;
      if(CopyBuffer(hRegimeSlowEMA,0,0,3,RegimeSlowEMA)<3) return false;
      if(CopyBuffer(hRegimeADX,0,0,3,RegimeADX)<3) return false;
   }

   return true;
}

string Trend()
{
   if(FastEMA[1]>SlowEMA[1]) return "BULLISH";
   if(FastEMA[1]<SlowEMA[1]) return "BEARISH";
   return "SIDEWAYS";
}

bool PullbackBuy()
{
   if(!InpUsePullback) return true;
   double atr=ATR[1];
   if(atr<=0) return false;

   double close=iClose(_Symbol,_Period,1);
   double low=iLow(_Symbol,_Period,1);
   double distance=MathAbs(close-FastEMA[1]);

   bool touched=(low<=FastEMA[1]+atr*InpPullbackATRDistance);
   bool recovered=(close>FastEMA[1]);
   if(touched && recovered) return true;

   for(int i=2;i<=MathMax(2,InpPullbackLookback+1);i++)
   {
      double l=iLow(_Symbol,_Period,i);
      double c=iClose(_Symbol,_Period,i);
      if(l<=FastEMA[i]+atr*InpPullbackATRDistance && c>FastEMA[i])
         return true;
   }

   // If the market is already close to the fast EMA, allow the signal.
   return distance<=atr*InpPullbackATRDistance;
}

bool PullbackSell()
{
   if(!InpUsePullback) return true;
   double atr=ATR[1];
   if(atr<=0) return false;

   double close=iClose(_Symbol,_Period,1);
   double high=iHigh(_Symbol,_Period,1);
   double distance=MathAbs(close-FastEMA[1]);

   bool touched=(high>=FastEMA[1]-atr*InpPullbackATRDistance);
   bool rejected=(close<FastEMA[1]);
   if(touched && rejected) return true;

   for(int i=2;i<=MathMax(2,InpPullbackLookback+1);i++)
   {
      double h=iHigh(_Symbol,_Period,i);
      double c=iClose(_Symbol,_Period,i);
      if(h>=FastEMA[i]-atr*InpPullbackATRDistance && c<FastEMA[i])
         return true;
   }

   return distance<=atr*InpPullbackATRDistance;
}

void GetSignals(bool &buy,bool &sell,string &trend)
{
   buy=false; sell=false;
   trend=Trend();

   double r=RSI[1];
   double adx=((InpUseADXFilter || InpUseMomentumEntry) && ArraySize(ADX)>1)?ADX[1]:0.0;

   bool adxOK=(!InpUseADXFilter || adx>=InpMinADX);

   bool buyMomentum=(r>=InpRSIBuyLevel);
   bool sellMomentum=(r<=InpRSISellLevel);

   if(InpUseRSIExtremeGuard)
   {
      if(r>InpMaxBuyRSI) buyMomentum=false;
      if(r<InpMinSellRSI) sellMomentum=false;
   }

   // Existing pullback/continuation setup.
   bool pullbackBuyOK=PullbackBuy();
   bool pullbackSellOK=PullbackSell();

   bool regularBuy=(trend=="BULLISH" && adxOK && buyMomentum && pullbackBuyOK);
   bool regularSell=(trend=="BEARISH" && adxOK && sellMomentum && pullbackSellOK);

   // Second setup: strong-trend momentum continuation. This is deliberately
   // stricter than the normal RSI threshold and uses the last closed candle.
   double o=iOpen(_Symbol,_Period,1);
   double c=iClose(_Symbol,_Period,1);
   double prevC=iClose(_Symbol,_Period,2);
   bool bullCandle=(c>o && c>=prevC);
   bool bearCandle=(c<o && c<=prevC);

   bool momentumBuy=(InpUseMomentumEntry && trend=="BULLISH" &&
                     adx>=InpMomentumMinADX && r>=InpMomentumBuyRSI &&
                     (!InpMomentumCandleConfirm || bullCandle));
   bool momentumSell=(InpUseMomentumEntry && trend=="BEARISH" &&
                      adx>=InpMomentumMinADX && r<=InpMomentumSellRSI &&
                      (!InpMomentumCandleConfirm || bearCandle));

   if(InpUseRSIExtremeGuard)
   {
      if(r>InpMaxBuyRSI) momentumBuy=false;
      if(r<InpMinSellRSI) momentumSell=false;
   }

   buy=InpAllowBuy && (regularBuy || momentumBuy);
   sell=InpAllowSell && (regularSell || momentumSell);
}

double CurrentATR()
{
   if(ArraySize(ATR)>1 && ATR[1]>0) return ATR[1];
   return 0.0;
}

bool VolatilityOK()
{
   if(!InpUseMinATRFilter || InpMinATRPoints<=0) return true;
   double atr=CurrentATR();
   double minAtr=(double)InpMinATRPoints*PointValue();
   if(atr<minAtr)
   {
      if(InpDebugMode)
         Print("[",EA_NAME,"] Volatility blocked: ATR=",DoubleToString(atr,DigitsValue()),
               " < ",DoubleToString(minAtr,DigitsValue()));
      return false;
   }
   return true;
}

bool IsVolShock(double &outRatio)
{
   outRatio=0.0;
   if(!InpUseVolShockGuard || InpVolShockLookback<3 || InpMaxATRSpikeRatio<=1.0)
      return false;
   if(ArraySize(ATR)<InpVolShockLookback+2)
      return false;

   double cur=ATR[1];
   if(cur<=0.0) return false;

   double sum=0.0;
   for(int i=2;i<2+InpVolShockLookback;i++)
      sum+=ATR[i];
   double avg=sum/(double)InpVolShockLookback;
   if(avg<=0.0) return false;

   outRatio=cur/avg;
   return (outRatio>InpMaxATRSpikeRatio);
}

string GetMarketRegime()
{
   double ratio=0.0;
   if(IsVolShock(ratio))
      return "VOL_SHOCK";

   if(!InpUseRegimeFilter)
      return "OFF";

   if(ArraySize(RegimeFastEMA)<2 || ArraySize(RegimeSlowEMA)<2 || ArraySize(RegimeADX)<2)
      return "WAIT";

   if(RegimeADX[1]<InpRegimeMinADX)
      return "CHOP";

   if(RegimeFastEMA[1]>RegimeSlowEMA[1]) return "BULL";
   if(RegimeFastEMA[1]<RegimeSlowEMA[1]) return "BEAR";
   return "FLAT";
}

bool RegimeOK(bool isBuy,string &rejectReason)
{
   rejectReason="";
   double ratio=0.0;
   if(IsVolShock(ratio))
   {
      rejectReason="Volatility shock (ATR "+DoubleToString(ratio,2)+"x avg)";
      return false;
   }

   if(!InpUseRegimeFilter) return true;

   if(ArraySize(RegimeFastEMA)<2 || ArraySize(RegimeSlowEMA)<2 || ArraySize(RegimeADX)<2)
   {
      rejectReason="Regime data unavailable";
      return false;
   }

   if(RegimeADX[1]<InpRegimeMinADX)
   {
      rejectReason="Higher-TF CHOP (ADX "+DoubleToString(RegimeADX[1],1)+" < "+DoubleToString(InpRegimeMinADX,1)+")";
      return false;
   }

   if(isBuy && RegimeFastEMA[1]<=RegimeSlowEMA[1])
   {
      rejectReason="Higher-TF regime not BULLISH";
      return false;
   }
   if(!isBuy && RegimeFastEMA[1]>=RegimeSlowEMA[1])
   {
      rejectReason="Higher-TF regime not BEARISH";
      return false;
   }
   return true;
}

int VolumeDigits(double step)
{
   int digits=0;
   double s=step;
   while(s<1.0 && digits<8) { s*=10.0; digits++; }
   return digits;
}

double FloorVolumeToStep(double requested)
{
   double maxVol=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(step<=0.0 || requested<=0.0) return 0.0;

   double v=MathMin(maxVol,requested);
   v=MathFloor((v+1e-12)/step)*step;
   return NormalizeDouble(v,VolumeDigits(step));
}

bool EstimateTradeMonetaryRisk(bool isBuy,double volume,double entryPrice,double slPrice,double &riskMoney)
{
   riskMoney=0.0;
   if(volume<=0.0 || entryPrice<=0.0 || slPrice<=0.0) return false;

   double point=PointValue();
   double bufferDist=(double)MathMax(0,InpCostBufferPoints)*point;
   double effectiveSL=isBuy?(slPrice-bufferDist):(slPrice+bufferDist);
   ENUM_ORDER_TYPE orderType=isBuy?ORDER_TYPE_BUY:ORDER_TYPE_SELL;

   double calcProfit=0.0;
   if(!OrderCalcProfit(orderType,_Symbol,volume,entryPrice,effectiveSL,calcProfit))
      return false;

   double slLoss=(calcProfit<0.0)?(-calcProfit):0.0;
   double estCommission=MathMax(0.0,InpEstCommissionPerLot)*volume;
   riskMoney=slLoss+estCommission;
   return (riskMoney>=0.0);
}

//------------------------- POSITION META STORAGE --------------------
int FindPositionMeta(long positionId)
{
   for(int i=0;i<ArraySize(PositionMetas);i++)
      if(PositionMetas[i].positionId==positionId) return i;
   return -1;
}

void SavePositionMeta(long positionId,double initialSL,double openPrice,double initialRiskMoney)
{
   if(positionId<=0) return;
   double riskPrice=MathAbs(openPrice-initialSL);

   int idx=FindPositionMeta(positionId);
   if(idx<0)
   {
      int sz=ArraySize(PositionMetas);
      ArrayResize(PositionMetas,sz+1);
      idx=sz;
   }
   PositionMetas[idx].positionId=positionId;
   PositionMetas[idx].initialSL=initialSL;
   PositionMetas[idx].initialRiskPrice=riskPrice;
   PositionMetas[idx].initialRiskMoney=initialRiskMoney;

   string base=GVPrefix()+"POS_"+IntegerToString(positionId)+"_";
   GlobalVariableSet(base+"ISL",initialSL);
   GlobalVariableSet(base+"IRP",riskPrice);
   GlobalVariableSet(base+"IRM",initialRiskMoney);
   if(!MQLInfoInteger(MQL_TESTER))
      GlobalVariablesFlush();
}

void RestoreOpenPositionMetas()
{
   ArrayResize(PositionMetas,0);
   double atr=CurrentATR();

   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;

      long posId=(long)PositionGetInteger(POSITION_IDENTIFIER);
      ENUM_POSITION_TYPE type=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double openPrice=PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL=PositionGetDouble(POSITION_SL);
      double vol=PositionGetDouble(POSITION_VOLUME);

      string base=GVPrefix()+"POS_"+IntegerToString(posId)+"_";
      double isl=0.0, irp=0.0, irm=0.0;

      if(GlobalVariableCheck(base+"ISL")) isl=GlobalVariableGet(base+"ISL");
      if(GlobalVariableCheck(base+"IRP")) irp=GlobalVariableGet(base+"IRP");
      if(GlobalVariableCheck(base+"IRM")) irm=GlobalVariableGet(base+"IRM");

      if(isl<=0.0)
      {
         bool slProtectsLoss=(type==POSITION_TYPE_BUY)?(curSL>0.0 && curSL<openPrice):(curSL>openPrice);
         if(slProtectsLoss)
            isl=curSL;
         else
         {
            double fallbackDist=(atr>0.0)?BuildSLDistance(atr):(InpFixedSLPoints*PointValue());
            isl=(type==POSITION_TYPE_BUY)?NormalizePrice(openPrice-fallbackDist):NormalizePrice(openPrice+fallbackDist);
         }
      }
      if(irp<=0.0) irp=MathAbs(openPrice-isl);
      if(irm<=0.0)
      {
         double est=0.0;
         if(EstimateTradeMonetaryRisk(type==POSITION_TYPE_BUY,vol,openPrice,isl,est))
            irm=est;
      }

      SavePositionMeta(posId,isl,openPrice,irm);
   }
}

void CleanupClosedPositionMetas()
{
   for(int i=ArraySize(PositionMetas)-1;i>=0;i--)
   {
      long posId=PositionMetas[i].positionId;
      bool stillOpen=false;
      for(int j=PositionsTotal()-1;j>=0;j--)
      {
         ulong ticket=PositionGetTicket(j);
         if(ticket==0) continue;
         if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
         if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
         if((long)PositionGetInteger(POSITION_IDENTIFIER)==posId)
         {
            stillOpen=true;
            break;
         }
      }
      if(!stillOpen)
      {
         string base=GVPrefix()+"POS_"+IntegerToString(posId)+"_";
         GlobalVariableDel(base+"ISL");
         GlobalVariableDel(base+"IRP");
         GlobalVariableDel(base+"IRM");

         int last=ArraySize(PositionMetas)-1;
         if(i!=last) PositionMetas[i]=PositionMetas[last];
         ArrayResize(PositionMetas,last);
      }
   }
}

double CurrentOpenRiskMoney()
{
   double totalRisk=0.0;
   double atr=CurrentATR();

   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;

      ENUM_POSITION_TYPE type=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      bool isBuy=(type==POSITION_TYPE_BUY);
      double openPrice=PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL=PositionGetDouble(POSITION_SL);
      double vol=PositionGetDouble(POSITION_VOLUME);
      double swap=PositionGetDouble(POSITION_SWAP);

      double effectiveSL=curSL;
      if(effectiveSL<=0.0)
      {
         // Conservative fallback if SL is missing on an open trade.
         double fallbackDist=(atr>0.0)?BuildSLDistance(atr):(InpFixedSLPoints*PointValue());
         effectiveSL=isBuy?(openPrice-fallbackDist):(openPrice+fallbackDist);
      }

      double slProfit=0.0;
      ENUM_ORDER_TYPE orderType=isBuy?ORDER_TYPE_BUY:ORDER_TYPE_SELL;
      if(OrderCalcProfit(orderType,_Symbol,vol,openPrice,effectiveSL,slProfit))
      {
         // Include negative swap and estimated commission; if SL is in profit
         // beyond costs, downside risk is 0.0.
         double posCost=MathMax(0.0,-swap)+MathMax(0.0,InpEstCommissionPerLot)*vol;
         double netAtSL=slProfit-posCost;
         if(netAtSL<0.0) totalRisk+=(-netAtSL);
      }
      else
      {
         // If OrderCalcProfit fails for an open trade, fall back to stored initial risk.
         long posId=(long)PositionGetInteger(POSITION_IDENTIFIER);
         int idx=FindPositionMeta(posId);
         if(idx>=0 && PositionMetas[idx].initialRiskMoney>0.0)
            totalRisk+=PositionMetas[idx].initialRiskMoney;
      }
   }
   return totalRisk;
}

double MaxCombinedRiskMoney()
{
   double equity=AccountInfoDouble(ACCOUNT_EQUITY);
   if(equity<=0.0) return 0.0;
   return equity*(InpMaxCombinedRiskPercent/100.0);
}

double RemainingRiskMoney()
{
   return MathMax(0.0,MaxCombinedRiskMoney()-CurrentOpenRiskMoney());
}

bool CalculateOrderVolume(bool isBuy,double entryPrice,double slPrice,
                          double &outVolume,double &outRiskMoney,string &rejectReason)
{
   outVolume=0.0;
   outRiskMoney=0.0;
   rejectReason="";

   double minVol=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double maxVol=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double step  =SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);

   if(minVol<=0.0 || maxVol<=0.0 || step<=0.0)
   {
      rejectReason="Invalid broker volume specs";
      return false;
   }

   double equity=AccountInfoDouble(ACCOUNT_EQUITY);
   if(equity<=0.0)
   {
      rejectReason="Invalid account equity";
      return false;
   }

   double remainingRisk=RemainingRiskMoney();
   if(remainingRisk<=0.0)
   {
      rejectReason="Combined risk cap ("+DoubleToString(InpMaxCombinedRiskPercent,2)+"%) reached";
      return false;
   }

   if(!InpUseRiskSizing)
   {
      double fixedVol=FloorVolumeToStep(InpLots);
      if(fixedVol<minVol)
      {
         rejectReason="Fixed lot below broker minVol";
         return false;
      }
      double fixedRisk=0.0;
      if(!EstimateTradeMonetaryRisk(isBuy,fixedVol,entryPrice,slPrice,fixedRisk))
      {
         rejectReason="OrderCalcProfit failed (fixed lot)";
         return false;
      }
      if(fixedRisk>remainingRisk+1e-6)
      {
         rejectReason="Fixed lot risk "+Money(fixedRisk)+" > remaining "+Money(remainingRisk);
         return false;
      }
      outVolume=fixedVol;
      outRiskMoney=fixedRisk;
      return true;
   }

   // Automatic risk-based sizing: strictly bounded by both initial risk %
   // and remaining combined basket risk budget. Never falls back to fixed lots.
   double perTradeBudget=equity*(InpRiskPercent/100.0);
   double allowedRisk=MathMin(perTradeBudget,remainingRisk);
   if(allowedRisk<=0.0)
   {
      rejectReason="No available risk budget";
      return false;
   }

   double riskForOneLot=0.0;
   if(!EstimateTradeMonetaryRisk(isBuy,1.0,entryPrice,slPrice,riskForOneLot) || riskForOneLot<=0.0)
   {
      rejectReason="OrderCalcProfit risk calculation failed";
      return false;
   }

   // Explicitly verify broker minimum volume against available risk budget.
   double riskForMinVol=0.0;
   if(!EstimateTradeMonetaryRisk(isBuy,minVol,entryPrice,slPrice,riskForMinVol) || riskForMinVol<=0.0)
   {
      rejectReason="Min-lot risk calculation failed";
      return false;
   }

   if(riskForMinVol>allowedRisk+1e-6)
   {
      rejectReason="Min lot ("+DoubleToString(minVol,VolumeDigits(step))+") risk "
                   +Money(riskForMinVol)+" > budget "+Money(allowedRisk);
      return false;
   }

   double rawVol=allowedRisk/riskForOneLot;
   double vol=FloorVolumeToStep(rawVol);

   // Never increase volume to satisfy broker minVol.
   if(vol<minVol)
   {
      rejectReason="Calculated vol < broker minVol ("+DoubleToString(minVol,VolumeDigits(step))+")";
      return false;
   }

   // Final exact verification at the floored volume.
   double exactRisk=0.0;
   if(!EstimateTradeMonetaryRisk(isBuy,vol,entryPrice,slPrice,exactRisk) || exactRisk<=0.0)
   {
      rejectReason="Final risk verification failed";
      return false;
   }

   while(exactRisk>allowedRisk+1e-6 && vol-step>=minVol-1e-12)
   {
      vol=NormalizeDouble(vol-step,VolumeDigits(step));
      if(!EstimateTradeMonetaryRisk(isBuy,vol,entryPrice,slPrice,exactRisk))
      {
         rejectReason="Step-down risk verification failed";
         return false;
      }
   }

   if(exactRisk>allowedRisk+1e-6 || vol<minVol)
   {
      rejectReason="Risk "+Money(exactRisk)+" exceeds budget "+Money(allowedRisk);
      return false;
   }

   outVolume=vol;
   outRiskMoney=exactRisk;
   return true;
}

bool StopsValid(bool buy,double price,double sl,double tp)
{
   double minDist=MinStopDistance();
   if(buy)
   {
      if(sl>0 && price-sl<minDist) return false;
      if(tp>0 && tp-price<minDist) return false;
   }
   else
   {
      if(sl>0 && sl-price<minDist) return false;
      if(tp>0 && price-tp<minDist) return false;
   }
   return true;
}

//------------------------- PROTECTION -------------------------------
datetime StartOfDay()
{
   MqlDateTime tm;
   TimeToStruct(TimeCurrent(),tm);
   tm.hour=0; tm.min=0; tm.sec=0;
   return StructToTime(tm);
}

void PersistDailyProtectionState()
{
   string base=GVPrefix();
   GlobalVariableSet(base+"DDAY",(double)DayStart);
   GlobalVariableSet(base+"DSEQ",DailyStartEquity);
   GlobalVariableSet(base+"DLOCK",DailyLossLocked?1.0:0.0);
   if(!MQLInfoInteger(MQL_TESTER))
      GlobalVariablesFlush();
}

void SyncDailyEquityReference()
{
   datetime todayStart=StartOfDay();
   string base=GVPrefix();

   // On startup or first call, restore persisted state if it belongs to today.
   if(DayStart==0 || DailyStartEquity<=0.0)
   {
      if(GlobalVariableCheck(base+"DDAY") && GlobalVariableCheck(base+"DSEQ"))
      {
         datetime savedDay=(datetime)MathRound(GlobalVariableGet(base+"DDAY"));
         double savedEq=GlobalVariableGet(base+"DSEQ");
         bool savedLock=GlobalVariableCheck(base+"DLOCK")?(GlobalVariableGet(base+"DLOCK")>0.5):false;

         if(savedDay==todayStart && savedEq>0.0)
         {
            DayStart=savedDay;
            DailyStartEquity=savedEq;
            DailyLossLocked=savedLock;
            return;
         }
      }
   }

   // Reset only when broker-server midnight rolls over to a new day (or no valid reference exists).
   if(DayStart!=todayStart || DailyStartEquity<=0.0)
   {
      DayStart=todayStart;
      DailyStartEquity=AccountInfoDouble(ACCOUNT_EQUITY);
      if(DailyStartEquity<=0.0)
         DailyStartEquity=AccountInfoDouble(ACCOUNT_BALANCE);
      DailyLossLocked=false;
      LastDailyLockState=false;
      TodayNetDirty=true;
      PersistDailyProtectionState();
   }
}

double DailyDrawdownPercent()
{
   SyncDailyEquityReference();
   if(DailyStartEquity<=0.0) return 0.0;
   double totalNet=TodayTotalNet();
   if(totalNet>=0.0) return 0.0;
   return ((-totalNet)/DailyStartEquity)*100.0;
}

double FloatingNet()
{
   double net=0.0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      net += PositionGetDouble(POSITION_PROFIT)
           + PositionGetDouble(POSITION_SWAP);
   }
   return net;
}

double TodayNet()
{
   if(!TodayNetDirty)
      return CachedTodayNet;

   datetime from=StartOfDay();
   datetime to=TimeCurrent();
   if(!HistorySelect(from,to)) return CachedTodayNet;

   double net=0.0;
   int n=HistoryDealsTotal();
   for(int i=0;i<n;i++)
   {
      ulong d=HistoryDealGetTicket(i);
      if(d==0) continue;
      if(HistoryDealGetString(d,DEAL_SYMBOL)!=_Symbol) continue;
      if((ulong)HistoryDealGetInteger(d,DEAL_MAGIC)!=InpMagicNumber) continue;

      ENUM_DEAL_ENTRY e=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(d,DEAL_ENTRY);
      if(e==DEAL_ENTRY_OUT || e==DEAL_ENTRY_OUT_BY)
      {
         net += HistoryDealGetDouble(d,DEAL_PROFIT)
              + HistoryDealGetDouble(d,DEAL_SWAP)
              + HistoryDealGetDouble(d,DEAL_COMMISSION)
              + HistoryDealGetDouble(d,DEAL_FEE);
      }
   }
   CachedTodayNet=net;
   TodayNetDirty=false;
   return CachedTodayNet;
}

double TodayTotalNet()
{
   return TodayNet()+FloatingNet();
}

bool ProtectionOK()
{
   SyncDailyEquityReference();

   bool dailyActive=false;
   bool consecutiveActive=false;
   double today=0.0;
   double dailyLimit=0.0;

   if(InpUseDailyLossLimit)
   {
      if(DailyStartEquity>0.0)
      {
         dailyLimit=DailyStartEquity*(InpMaxDailyLossPercent/100.0);
         today=TodayTotalNet();
         if(today<=-dailyLimit && !DailyLossLocked)
         {
            DailyLossLocked=true;
            PersistDailyProtectionState();
         }
         dailyActive=(DailyLossLocked || today<=-dailyLimit);
      }
   }

   if(InpUseConsecutiveLossLimit)
      consecutiveActive=(ConsecutiveLosses>=InpMaxConsecutiveLosses);

   if(InpDebugMode)
   {
      if(!ProtectionStateInitialized || dailyActive!=LastDailyLockState)
      {
         if(dailyActive)
            Print("[",EA_NAME,"] DAILY LOSS LIMIT ACTIVE | today=",Money(today)," | limit=-",Money(dailyLimit));
         else if(ProtectionStateInitialized && LastDailyLockState)
            Print("[",EA_NAME,"] DAILY LOSS LIMIT CLEARED");
      }
      if(!ProtectionStateInitialized || consecutiveActive!=LastConsecutiveLockState)
      {
         if(consecutiveActive)
            Print("[",EA_NAME,"] CONSECUTIVE LOSS LIMIT ACTIVE | losses=",ConsecutiveLosses);
         else if(ProtectionStateInitialized && LastConsecutiveLockState)
            Print("[",EA_NAME,"] CONSECUTIVE LOSS LIMIT CLEARED | losses=",ConsecutiveLosses);
      }
   }
   LastDailyLockState=dailyActive;
   LastConsecutiveLockState=consecutiveActive;
   ProtectionStateInitialized=true;
   return !dailyActive && !consecutiveActive;
}

//------------------------- SESSION & NEWS ---------------------------
bool SessionOK()
{
   if(!InpUseSessionFilter) return true;

   MqlDateTime tm;
   TimeToStruct(TimeCurrent(),tm);

   int startH=MathMax(0,MathMin(23,InpSessionStartHour));
   int endH  =MathMax(0,MathMin(23,InpSessionEndHour));

   bool inSession=false;
   if(startH==endH)
      inSession=true;
   else if(startH<endH)
      inSession=(tm.hour>=startH && tm.hour<endH);
   else
      inSession=(tm.hour>=startH || tm.hour<endH);

   bool locked=!inSession;
   if(InpDebugMode)
   {
      if(!SessionStateInitialized || locked!=LastSessionLockState)
      {
         if(locked)
            Print("[",EA_NAME,"] SESSION FILTER ACTIVE | hour=",tm.hour,
                  " | allowed=",startH,":00-",endH,":00");
         else if(SessionStateInitialized && LastSessionLockState)
            Print("[",EA_NAME,"] SESSION OPEN | hour=",tm.hour,
                  " | allowed=",startH,":00-",endH,":00");
      }
   }
   LastSessionLockState=locked;
   SessionStateInitialized=true;
   return inSession;
}

void LoadTesterNewsCSV()
{
   ArrayResize(TesterNews,0);
   if(!MQLInfoInteger(MQL_TESTER) || !InpUseNewsFilter || !InpUseTesterNewsCSV)
      return;

   int fh=FileOpen(InpTesterNewsCSVFile,FILE_READ|FILE_TXT|FILE_ANSI);
   if(fh==INVALID_HANDLE)
   {
      Print("[",EA_NAME,"] Tester CSV news file not found: ",InpTesterNewsCSVFile,
            " (running without historical news filter)");
      return;
   }

   while(!FileIsEnding(fh))
   {
      string line=FileReadString(fh);
      StringTrimLeft(line);
      StringTrimRight(line);
      if(StringLen(line)<10 || StringSubstr(line,0,1)=="#") continue;

      string parts[];
      int cnt=StringSplit(line,',',parts);
      if(cnt<3) continue;

      datetime dt=StringToTime(parts[0]);
      if(dt<=0) continue;

      string curr=parts[1];
      StringToUpper(curr);
      string impStr=parts[2];
      StringToUpper(impStr);

      int imp=1;
      if(StringFind(impStr,"HIGH")>=0 || impStr=="3") imp=3;
      else if(StringFind(impStr,"MED")>=0 || StringFind(impStr,"MOD")>=0 || impStr=="2") imp=2;

      string ttl=(cnt>=4)?parts[3]:"Event";

      int sz=ArraySize(TesterNews);
      ArrayResize(TesterNews,sz+1);
      TesterNews[sz].time=dt;
      TesterNews[sz].currency=curr;
      TesterNews[sz].importance=imp;
      TesterNews[sz].title=ttl;
   }
   FileClose(fh);
   Print("[",EA_NAME,"] Loaded ",ArraySize(TesterNews)," historical news events from ",InpTesterNewsCSVFile);
}

bool HasBlockingNewsForCurrency(string currency,datetime fromTime,datetime toTime,
                                ENUM_CALENDAR_EVENT_IMPORTANCE minImp,string &eventLabel)
{
   if(StringLen(currency)<3) return false;

   MqlCalendarValue values[];
   int count=CalendarValueHistory(values,fromTime,toTime,NULL,currency);
   if(count<=0) return false;

   for(int i=0;i<count;i++)
   {
      MqlCalendarEvent ev;
      if(!CalendarEventById(values[i].event_id,ev)) continue;
      if(ev.importance>=minImp)
      {
         eventLabel=currency+": "+ev.name;
         return true;
      }
   }
   return false;
}

bool NewsOK()
{
   if(!InpUseNewsFilter)
   {
      CachedNewsOK=true;
      CachedNewsEvent="";
      return true;
   }

   // MT5 blocks native Economic Calendar access inside the Strategy Tester.
   if(MQLInfoInteger(MQL_TESTER))
   {
      if(!InpUseTesterNewsCSV || ArraySize(TesterNews)==0)
      {
         CachedNewsOK=true;
         CachedNewsEvent="TESTER_NO_HIST";
         return true;
      }

      datetime nowT=TimeCurrent();
      if(LastNewsCheckTime>0 && (nowT-LastNewsCheckTime)<60)
         return CachedNewsOK;
      LastNewsCheckTime=nowT;

      datetime fromT=nowT-(datetime)(MathMax(0,InpNewsMinutesAfter)*60);
      datetime toT  =nowT+(datetime)(MathMax(0,InpNewsMinutesBefore)*60);
      int minImpT=InpNewsHighImpactOnly?3:2;
      string bCurr=SymbolInfoString(_Symbol,SYMBOL_CURRENCY_BASE);
      string pCurr=SymbolInfoString(_Symbol,SYMBOL_CURRENCY_PROFIT);

      bool blk=false;
      string lbl="";
      for(int i=0;i<ArraySize(TesterNews);i++)
      {
         if(TesterNews[i].time<fromT || TesterNews[i].time>toT) continue;
         if(TesterNews[i].importance<minImpT) continue;
         if(TesterNews[i].currency==bCurr || TesterNews[i].currency==pCurr)
         {
            blk=true;
            lbl=TesterNews[i].currency+": "+TesterNews[i].title;
            break;
         }
      }
      CachedNewsOK=!blk;
      CachedNewsEvent=blk?lbl:"TESTER_CSV";
      return CachedNewsOK;
   }

   datetime now=TimeCurrent();
   if(LastNewsCheckTime>0 && (now-LastNewsCheckTime)<60)
      return CachedNewsOK;

   LastNewsCheckTime=now;

   datetime fromTime=now-(datetime)(MathMax(0,InpNewsMinutesAfter)*60);
   datetime toTime  =now+(datetime)(MathMax(0,InpNewsMinutesBefore)*60);
   ENUM_CALENDAR_EVENT_IMPORTANCE minImp=InpNewsHighImpactOnly
      ? CALENDAR_IMPORTANCE_HIGH
      : CALENDAR_IMPORTANCE_MODERATE;

   string baseCurr  =SymbolInfoString(_Symbol,SYMBOL_CURRENCY_BASE);
   string profitCurr=SymbolInfoString(_Symbol,SYMBOL_CURRENCY_PROFIT);
   string evLabel="";

   bool blocked=HasBlockingNewsForCurrency(baseCurr,fromTime,toTime,minImp,evLabel);
   if(!blocked && profitCurr!=baseCurr)
      blocked=HasBlockingNewsForCurrency(profitCurr,fromTime,toTime,minImp,evLabel);

   CachedNewsOK=!blocked;
   CachedNewsEvent=blocked?evLabel:"";

   if(InpDebugMode)
   {
      if(!NewsStateInitialized || blocked!=LastNewsLockState)
      {
         if(blocked)
            Print("[",EA_NAME,"] NEWS BLACKOUT ACTIVE | ",evLabel);
         else if(NewsStateInitialized && LastNewsLockState)
            Print("[",EA_NAME,"] NEWS BLACKOUT CLEARED");
      }
   }
   LastNewsLockState=blocked;
   NewsStateInitialized=true;
   return CachedNewsOK;
}

//------------------------- ORDER ENTRY ------------------------------
long FindOpenedPositionId(ulong orderTicket,ulong dealTicket)
{
   if(dealTicket>0 && HistoryDealSelect(dealTicket))
   {
      long pid=(long)HistoryDealGetInteger(dealTicket,DEAL_POSITION_ID);
      if(pid>0) return pid;
   }
   if(orderTicket>0 && PositionSelectByTicket(orderTicket))
      return (long)PositionGetInteger(POSITION_IDENTIFIER);

   datetime newest=0;
   long bestId=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong t=PositionGetTicket(i);
      if(t==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      datetime pt=(datetime)PositionGetInteger(POSITION_TIME);
      if(pt>=newest)
      {
         newest=pt;
         bestId=(long)PositionGetInteger(POSITION_IDENTIFIER);
      }
   }
   return bestId;
}

bool OpenBuy()
{
   if(!InpAllowBuy) { RecordRejection("BUY disabled"); return false; }
   if(CountPositions()>=InpMaxOpenPositions) { RecordRejection("Max open positions reached"); return false; }
   if(iTime(_Symbol,_Period,0)==LastEntryBarTime) { RecordRejection("Duplicate bar entry blocked"); return false; }
   if(!ProtectionOK()) { RecordRejection("Daily/streak protection active"); return false; }
   if(!SessionOK()) { RecordRejection("Outside trading session"); return false; }
   if(!NewsOK()) { RecordRejection("News blackout: "+CachedNewsEvent); return false; }
   if(!SpreadOK()) { RecordRejection("Spread "+IntegerToString((int)SpreadPoints())+" > "+IntegerToString((int)InpMaxSpreadPoints)); return false; }
   if(!SpacingOK()) { RecordRejection("Min entry spacing ("+IntegerToString(InpMinMinutesBetweenTrades)+"m)"); return false; }
   if(!VolatilityOK()) { RecordRejection("ATR below minimum volatility"); return false; }
   string regRej="";
   if(!RegimeOK(true,regRej)) { RecordRejection("BUY "+regRej); return false; }

   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double atr=CurrentATR();
   if(ask<=0.0) { RecordRejection("Invalid Ask price"); return false; }

   double slDist=BuildSLDistance(atr);
   double tpDist=BuildTPDistance(atr,slDist);

   double sl=NormalizePrice(ask-slDist);
   double tp=NormalizePrice(ask+tpDist);

   if(!StopsValid(true,ask,sl,tp))
   {
      RecordRejection("BUY invalid stops vs broker level");
      return false;
   }

   double volume=0.0, riskMoney=0.0;
   string rejReason="";
   if(!CalculateOrderVolume(true,ask,sl,volume,riskMoney,rejReason))
   {
      RecordRejection("BUY "+rejReason);
      return false;
   }

   if(!ExposureOK(volume))
   {
      RecordRejection("BUY max total lots exceeded");
      return false;
   }

   Trade.SetExpertMagicNumber(InpMagicNumber);
   Trade.SetTypeFillingBySymbol(_Symbol);
   ResetLastError();

   if(InpDebugMode)
      Print("[",EA_NAME,"] BUY | vol=",volume,
            " | risk=",Money(riskMoney),
            " | price=",DoubleToString(ask,DigitsValue()),
            " | SL=",DoubleToString(sl,DigitsValue()),
            " | TP=",DoubleToString(tp,DigitsValue()));

   bool ok=Trade.Buy(volume,_Symbol,0.0,sl,tp,"Project Alpha Lite v0.3.0 BUY");
   uint rc=Trade.ResultRetcode();
   int err=GetLastError();

   if(InpDebugMode)
      Print("[",EA_NAME,"] BUY retcode=",rc,
            " | ",Trade.ResultRetcodeDescription(),
            " | order=",Trade.ResultOrder(),
            " | deal=",Trade.ResultDeal(),
            " | error=",err);

   if(ok && (rc==TRADE_RETCODE_DONE || rc==TRADE_RETCODE_DONE_PARTIAL))
   {
      double execPrice=Trade.ResultPrice()>0.0?Trade.ResultPrice():ask;
      long posId=FindOpenedPositionId(Trade.ResultOrder(),Trade.ResultDeal());
      if(posId>0)
         SavePositionMeta(posId,sl,execPrice,riskMoney);

      LastEntryTime=TimeCurrent();
      LastEntryBarTime=iTime(_Symbol,_Period,0);
      LastEntryPrice=execPrice;
      RecordAcceptance("BUY "+DoubleToString(volume,2)+" risk="+Money(riskMoney));
      return true;
   }

   RecordRejection("BUY exec failed rc="+IntegerToString((int)rc)+" ("+Trade.ResultRetcodeDescription()+")");
   return false;
}

bool OpenSell()
{
   if(!InpAllowSell) { RecordRejection("SELL disabled"); return false; }
   if(CountPositions()>=InpMaxOpenPositions) { RecordRejection("Max open positions reached"); return false; }
   if(iTime(_Symbol,_Period,0)==LastEntryBarTime) { RecordRejection("Duplicate bar entry blocked"); return false; }
   if(!ProtectionOK()) { RecordRejection("Daily/streak protection active"); return false; }
   if(!SessionOK()) { RecordRejection("Outside trading session"); return false; }
   if(!NewsOK()) { RecordRejection("News blackout: "+CachedNewsEvent); return false; }
   if(!SpreadOK()) { RecordRejection("Spread "+IntegerToString((int)SpreadPoints())+" > "+IntegerToString((int)InpMaxSpreadPoints)); return false; }
   if(!SpacingOK()) { RecordRejection("Min entry spacing ("+IntegerToString(InpMinMinutesBetweenTrades)+"m)"); return false; }
   if(!VolatilityOK()) { RecordRejection("ATR below minimum volatility"); return false; }
   string regRej="";
   if(!RegimeOK(false,regRej)) { RecordRejection("SELL "+regRej); return false; }

   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double atr=CurrentATR();
   if(bid<=0.0) { RecordRejection("Invalid Bid price"); return false; }

   double slDist=BuildSLDistance(atr);
   double tpDist=BuildTPDistance(atr,slDist);

   double sl=NormalizePrice(bid+slDist);
   double tp=NormalizePrice(bid-tpDist);

   if(!StopsValid(false,bid,sl,tp))
   {
      RecordRejection("SELL invalid stops vs broker level");
      return false;
   }

   double volume=0.0, riskMoney=0.0;
   string rejReason="";
   if(!CalculateOrderVolume(false,bid,sl,volume,riskMoney,rejReason))
   {
      RecordRejection("SELL "+rejReason);
      return false;
   }

   if(!ExposureOK(volume))
   {
      RecordRejection("SELL max total lots exceeded");
      return false;
   }

   Trade.SetExpertMagicNumber(InpMagicNumber);
   Trade.SetTypeFillingBySymbol(_Symbol);
   ResetLastError();

   if(InpDebugMode)
      Print("[",EA_NAME,"] SELL | vol=",volume,
            " | risk=",Money(riskMoney),
            " | price=",DoubleToString(bid,DigitsValue()),
            " | SL=",DoubleToString(sl,DigitsValue()),
            " | TP=",DoubleToString(tp,DigitsValue()));

   bool ok=Trade.Sell(volume,_Symbol,0.0,sl,tp,"Project Alpha Lite v0.3.0 SELL");
   uint rc=Trade.ResultRetcode();
   int err=GetLastError();

   if(InpDebugMode)
      Print("[",EA_NAME,"] SELL retcode=",rc,
            " | ",Trade.ResultRetcodeDescription(),
            " | order=",Trade.ResultOrder(),
            " | deal=",Trade.ResultDeal(),
            " | error=",err);

   if(ok && (rc==TRADE_RETCODE_DONE || rc==TRADE_RETCODE_DONE_PARTIAL))
   {
      double execPrice=Trade.ResultPrice()>0.0?Trade.ResultPrice():bid;
      long posId=FindOpenedPositionId(Trade.ResultOrder(),Trade.ResultDeal());
      if(posId>0)
         SavePositionMeta(posId,sl,execPrice,riskMoney);

      LastEntryTime=TimeCurrent();
      LastEntryBarTime=iTime(_Symbol,_Period,0);
      LastEntryPrice=execPrice;
      RecordAcceptance("SELL "+DoubleToString(volume,2)+" risk="+Money(riskMoney));
      return true;
   }

   RecordRejection("SELL exec failed rc="+IntegerToString((int)rc)+" ("+Trade.ResultRetcodeDescription()+")");
   return false;
}

//------------------------- POSITION MANAGEMENT ---------------------
bool CloseTicket(ulong ticket,string reason)
{
   if(ticket==0 || !PositionSelectByTicket(ticket)) return false;
   if(PositionGetString(POSITION_SYMBOL)!=_Symbol) return false;
   if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) return false;

   ENUM_POSITION_TYPE type=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   datetime openTime=(datetime)PositionGetInteger(POSITION_TIME);
   long held=(long)(TimeCurrent()-openTime);

   Print("[",EA_NAME,"] Closing #",ticket," | ",
         type==POSITION_TYPE_BUY?"BUY":"SELL",
         " | held=",held/3600,"h ",(held%3600)/60,"m",
         " | reason=",reason);

   ResetLastError();
   bool ok=Trade.PositionClose(ticket);

   Print("[",EA_NAME,"] CLOSE retcode=",Trade.ResultRetcode(),
         " | ",Trade.ResultRetcodeDescription(),
         " | error=",GetLastError());

   return ok && (Trade.ResultRetcode()==TRADE_RETCODE_DONE ||
                 Trade.ResultRetcode()==TRADE_RETCODE_DONE_PARTIAL);
}

int CloseType(ENUM_POSITION_TYPE type,string reason)
{
   int closed=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)!=type) continue;

      if(CloseTicket(ticket,reason)) closed++;
   }
   return closed;
}

bool IsPositionProtected(ENUM_POSITION_TYPE type,double openPrice,double sl)
{
   if(sl<=0.0) return false;
   if(type==POSITION_TYPE_BUY)  return (sl>=openPrice);
   if(type==POSITION_TYPE_SELL) return (sl<=openPrice);
   return false;
}

void ManageTimeExit()
{
   if(!InpUseTimeExit || InpMaxTradeMinutes<=0) return;

   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;

      if(InpTimeExitOnlyIfStagnant)
      {
         ENUM_POSITION_TYPE type=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
         double openPrice=PositionGetDouble(POSITION_PRICE_OPEN);
         double sl=PositionGetDouble(POSITION_SL);
         if(IsPositionProtected(type,openPrice,sl)) continue;
      }

      datetime open=(datetime)PositionGetInteger(POSITION_TIME);
      if(open>0 && TimeCurrent()-open >= InpMaxTradeMinutes*60)
         CloseTicket(ticket,"stagnant trade duration limit");
   }
}

bool CanModifySL(ENUM_POSITION_TYPE type,double currentSL,double currentTP,double newSL,double bid,double ask)
{
   double minDist=SafeStopDistance(0.0);
   double freeze=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL)*PointValue();

   if(type==POSITION_TYPE_BUY)
   {
      if(currentSL>0.0 && freeze>0.0 && (bid-currentSL)<=freeze) return false;
      if(currentTP>0.0 && freeze>0.0 && (currentTP-bid)<=freeze) return false;
      if(newSL>=bid-minDist) return false;
      if(currentSL>0.0 && newSL<=currentSL) return false;
   }
   else
   {
      if(currentSL>0.0 && freeze>0.0 && (currentSL-ask)<=freeze) return false;
      if(currentTP>0.0 && freeze>0.0 && (ask-currentTP)<=freeze) return false;
      if(newSL<=ask+minDist) return false;
      if(currentSL>0.0 && newSL>=currentSL) return false;
   }
   return true;
}

void ManageBreakEvenTrailing()
{
   double atr=CurrentATR();
   double point=PointValue();
   if(atr<=0) return;

   datetime currentBar=iTime(_Symbol,_Period,0);
   bool allowTrail=true;
   if(InpTrailOncePerBar && currentBar==LastTrailBar)
      allowTrail=false;

   bool movedAny=false;

   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;

      ENUM_POSITION_TYPE type=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double open=PositionGetDouble(POSITION_PRICE_OPEN);
      double sl=PositionGetDouble(POSITION_SL);
      double tp=PositionGetDouble(POSITION_TP);
      double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
      double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);

      // Use persisted original stop-loss risk so R-multiples stay exact after
      // break-even and trailing-stop modifications (including across restarts).
      long posId=(long)PositionGetInteger(POSITION_IDENTIFIER);
      int metaIdx=FindPositionMeta(posId);
      double initialRisk=0.0;
      if(metaIdx>=0 && PositionMetas[metaIdx].initialRiskPrice>0.0)
         initialRisk=PositionMetas[metaIdx].initialRiskPrice;
      else
      {
         if(type==POSITION_TYPE_BUY)
            initialRisk=(sl>0.0 && sl<open)?(open-sl):(atr*InpATR_SL_Multiplier);
         else
            initialRisk=(sl>open)?(sl-open):(atr*InpATR_SL_Multiplier);

         if(initialRisk>0.0 && posId>0)
         {
            double inferredSL=(type==POSITION_TYPE_BUY)?NormalizePrice(open-initialRisk):NormalizePrice(open+initialRisk);
            double vol=PositionGetDouble(POSITION_VOLUME);
            double estMoney=0.0;
            EstimateTradeMonetaryRisk(type==POSITION_TYPE_BUY,vol,open,inferredSL,estMoney);
            SavePositionMeta(posId,inferredSL,open,estMoney);
         }
      }

      if(initialRisk<=0) continue;

      double profitDistance=(type==POSITION_TYPE_BUY)?bid-open:open-ask;
      double r=profitDistance/initialRisk;
      double newSL=sl;
      bool change=false;

      if(InpUseBreakEven && r>=InpBreakEvenAtR)
      {
         double beOffset=InpBreakEvenOffsetPoints*point;
         if(type==POSITION_TYPE_BUY)
         {
            double candidate=NormalizePrice(open+beOffset);
            if((sl==0 || candidate>sl) && candidate<bid-SafeStopDistance(0.0))
            {
               newSL=candidate; change=true;
            }
         }
         else
         {
            double candidate=NormalizePrice(open-beOffset);
            if((sl==0 || candidate<sl) && candidate>ask+SafeStopDistance(0.0))
            {
               newSL=candidate; change=true;
            }
         }
      }

      if(InpUseTrailingStop && allowTrail && r>=InpTrailStartR)
      {
         double trailDist=SafeStopDistance(atr*InpTrailATRMultiplier);
         double minStep=InpTrailMinStepPoints*point;

         if(type==POSITION_TYPE_BUY)
         {
            double candidate=NormalizePrice(bid-trailDist);
            if(candidate>newSL && candidate<bid-SafeStopDistance(0.0) &&
               (newSL==0 || candidate-newSL>=minStep))
            {
               newSL=candidate; change=true;
            }
         }
         else
         {
            double candidate=NormalizePrice(ask+trailDist);
            if((newSL==0 || candidate<newSL) && candidate>ask+SafeStopDistance(0.0) &&
               (newSL==0 || newSL-candidate>=minStep))
            {
               newSL=candidate; change=true;
            }
         }
      }

      if(change && CanModifySL(type,sl,tp,newSL,bid,ask))
      {
         ResetLastError();
         bool ok=Trade.PositionModify(ticket,newSL,tp);
         uint rc=Trade.ResultRetcode();

         if(ok && (rc==TRADE_RETCODE_DONE || rc==TRADE_RETCODE_DONE_PARTIAL))
         {
            movedAny=true;
            if(InpDebugMode)
               Print("[",EA_NAME,"] Position #",ticket,
                     " SL moved to ",DoubleToString(newSL,DigitsValue()),
                     " | R=",DoubleToString(r,2));
         }
         else if(InpDebugMode)
            Print("[",EA_NAME,"] SL modify failed #",ticket,
                  " | retcode=",rc,
                  " | ",Trade.ResultRetcodeDescription(),
                  " | error=",GetLastError());
      }
   }

   if(movedAny && InpTrailOncePerBar)
      LastTrailBar=currentBar;
}



int CloseTypeOpposite(ENUM_POSITION_TYPE type,string reason)
{
   int closed=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)!=type) continue;

      if(InpOppositeExitSkipProtected)
      {
         double openPrice=PositionGetDouble(POSITION_PRICE_OPEN);
         double sl=PositionGetDouble(POSITION_SL);
         if(IsPositionProtected(type,openPrice,sl)) continue;
      }

      if(CloseTicket(ticket,reason)) closed++;
   }
   return closed;
}

void ManageOpposite(bool buySignal,bool sellSignal)
{
   if(!InpUseOppositeSignalExit) return;

   if(buySignal)
   {
      int n=CloseTypeOpposite(POSITION_TYPE_SELL,"opposite BUY signal");
      if(n>0) Print("[",EA_NAME,"] Closed ",n," SELL position(s) on opposite signal.");
   }
   else if(sellSignal)
   {
      int n=CloseTypeOpposite(POSITION_TYPE_BUY,"opposite SELL signal");
      if(n>0) Print("[",EA_NAME,"] Closed ",n," BUY position(s) on opposite signal.");
   }
}

bool AddEntryAllowed(bool buy)
{
   if(!InpProgressiveEntries) return true;

   ENUM_POSITION_TYPE wantedType=buy?POSITION_TYPE_BUY:POSITION_TYPE_SELL;
   datetime latestTime=0;
   double latestPrice=0.0;
   bool found=false;

   // Base progressive-entry spacing on the newest existing position of the
   // same direction. This also restores the reference after an EA restart.
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)!=wantedType) continue;
      if(InpAddOnlyWhenProtected)
      {
         double openP=PositionGetDouble(POSITION_PRICE_OPEN);
         double curSL=PositionGetDouble(POSITION_SL);
         if(!IsPositionProtected(wantedType,openP,curSL))
            return false;
      }
      datetime t=(datetime)PositionGetInteger(POSITION_TIME);
      if(t>=latestTime)
      {
         latestTime=t;
         latestPrice=PositionGetDouble(POSITION_PRICE_OPEN);
         found=true;
      }
   }

   if(!found) return true;
   double atr=CurrentATR();
   if(atr<=0 || latestPrice<=0) return false;

   double threshold=atr*InpMinAddATR;
   if(buy)
   {
      double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
      return ask>=latestPrice+threshold;
   }

   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   return bid<=latestPrice-threshold;
}

//------------------------- STATS ------------------------------------
int FindPositionResult(ClosedPositionResult &items[],long identifier)
{
   for(int i=0;i<ArraySize(items);i++)
      if(items[i].identifier==identifier) return i;
   return -1;
}

bool IsPositionStillOpen(long identifier)
{
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      if((long)PositionGetInteger(POSITION_IDENTIFIER)==identifier) return true;
   }
   return false;
}

void CollectClosedPositionResults(ClosedPositionResult &items[],datetime from=0)
{
   ArrayResize(items,0);
   if(from<=0) from=TimeCurrent()-86400*30;
   datetime to=TimeCurrent();
   if(!HistorySelect(from,to)) return;

   int n=HistoryDealsTotal();
   for(int i=0;i<n;i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      if(HistoryDealGetString(deal,DEAL_SYMBOL)!=_Symbol) continue;
      if((ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=InpMagicNumber) continue;

      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY) continue;

      long identifier=(long)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
      if(identifier<=0) continue;
      int index=FindPositionResult(items,identifier);
      if(index<0)
      {
         int size=ArraySize(items);
         ArrayResize(items,size+1);
         items[size].identifier=identifier;
         items[size].net=0.0;
         items[size].lastClose=0;
         index=size;
      }

      items[index].net+=HistoryDealGetDouble(deal,DEAL_PROFIT)
                       +HistoryDealGetDouble(deal,DEAL_SWAP)
                       +HistoryDealGetDouble(deal,DEAL_COMMISSION)
                       +HistoryDealGetDouble(deal,DEAL_FEE);
      datetime closeTime=(datetime)HistoryDealGetInteger(deal,DEAL_TIME);
      if(closeTime>items[index].lastClose) items[index].lastClose=closeTime;
   }

   // Exclude positions that are only partially closed and remain open.
   for(int j=ArraySize(items)-1;j>=0;j--)
   {
      if(IsPositionStillOpen(items[j].identifier))
      {
         int last=ArraySize(items)-1;
         if(j!=last) items[j]=items[last];
         ArrayResize(items,last);
      }
   }

   // Sort newest completed position first for consecutive-loss calculation.
   for(int a=0;a<ArraySize(items)-1;a++)
      for(int b=a+1;b<ArraySize(items);b++)
         if(items[b].lastClose>items[a].lastClose)
         {
            ClosedPositionResult tmp=items[a];
            items[a]=items[b];
            items[b]=tmp;
         }
}

void UpdateStats()
{
   ClosedPositionResult results[];
   CollectClosedPositionResults(results);
   SessionClosed=ArraySize(results);
   SessionWins=0;
   SessionLosses=0;
   SessionNet=0.0;
   for(int i=0;i<ArraySize(results);i++)
   {
      SessionNet+=results[i].net;
      if(results[i].net>=0) SessionWins++;
      else SessionLosses++;
   }
}

void UpdateConsecutiveLosses()
{
   ClosedPositionResult results[];
   // Consecutive-loss protection is evaluated using completed positions
   // closed since broker-server midnight, so the counter resets each day.
   CollectClosedPositionResults(results,StartOfDay());
   ConsecutiveLosses=0;
   for(int i=0;i<ArraySize(results);i++)
   {
      if(results[i].net<0) ConsecutiveLosses++;
      else break;
   }
}

//------------------------- DASHBOARD --------------------------------
void Label(string name,string text,int x,int y,int size=9)
{
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetString(0,name,OBJPROP_FONT,"Consolas");
   ObjectSetString(0,name,OBJPROP_TEXT,text);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
}

void DashboardDelete()
{
   string n[]={
      "A2_BG","A2_Title","A2_Status","A2_Symbol","A2_Balance","A2_Equity",
      "A2_DayReal","A2_DayFloat","A2_DayDD","A2_OpenRisk","A2_RemRisk",
      "A2_Trend","A2_RSI","A2_ADX","A2_ATR","A2_Spread","A2_Pos",
      "A2_Signal","A2_Stats","A2_Net","A2_Protect","A2_Exit",
      "A2_Regime","A2_Session","A2_News","A2_Reject"
   };
   for(int i=0;i<ArraySize(n);i++) ObjectDelete(0,n[i]);
}

void Dashboard()
{
   if(!InpShowDashboard) { DashboardDelete(); return; }

   if(ObjectFind(0,"A2_BG")<0) ObjectCreate(0,"A2_BG",OBJ_RECTANGLE_LABEL,0,0,0);
   ObjectSetInteger(0,"A2_BG",OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,"A2_BG",OBJPROP_XDISTANCE,12);
   ObjectSetInteger(0,"A2_BG",OBJPROP_YDISTANCE,22);
   ObjectSetInteger(0,"A2_BG",OBJPROP_XSIZE,370);
   ObjectSetInteger(0,"A2_BG",OBJPROP_YSIZE,522);
   ObjectSetInteger(0,"A2_BG",OBJPROP_BGCOLOR,clrBlack);
   ObjectSetInteger(0,"A2_BG",OBJPROP_BORDER_COLOR,clrDimGray);
   ObjectSetInteger(0,"A2_BG",OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,"A2_BG",OBJPROP_HIDDEN,true);

   bool b=false,s=false; string tr="WAITING";
   if(ReadIndicators()) GetSignals(b,s,tr);

   UpdateStats();

   double balance  =AccountInfoDouble(ACCOUNT_BALANCE);
   double equity   =AccountInfoDouble(ACCOUNT_EQUITY);
   string curr     =AccountInfoString(ACCOUNT_CURRENCY);
   double dayReal  =TodayNet();
   double dayFloat =FloatingNet();
   double dayDD    =DailyDrawdownPercent();
   double openRisk =CurrentOpenRiskMoney();
   double remRisk  =RemainingRiskMoney();
   double openRiskPct=(equity>0.0)?(openRisk/equity*100.0):0.0;
   double remRiskPct =(equity>0.0)?(remRisk/equity*100.0):0.0;

   string sig=b?"BUY READY":(s?"SELL READY":"WAIT");
   bool protOK=ProtectionOK();
   string protection=DailyLossLocked?"DAILY LOCKED":(protOK?"OK":"BLOCKED");

   bool sessOK=SessionOK();
   string sessTxt=InpUseSessionFilter
      ? ((sessOK?"OPEN ":"CLOSED ")+"("+IntegerToString(InpSessionStartHour)+":00-"+IntegerToString(InpSessionEndHour)+":00)")
      : "OFF";

   bool newsOK=NewsOK();
   string newsTxt=!InpUseNewsFilter ? "OFF"
      : (MQLInfoInteger(MQL_TESTER) ? (InpUseTesterNewsCSV&&ArraySize(TesterNews)>0?(newsOK?"TESTER CSV OK":"TESTER CSV BLOCK"):"TESTER (NO HIST NEWS)")
      : (newsOK ? "CLEAR" : "BLACKOUT ("+CachedNewsEvent+")"));

   string rejDisplay=LastRejectionReason;
   if(StringLen(rejDisplay)>34) rejDisplay=StringSubstr(rejDisplay,0,34)+"..";

   int y=32;
   Label("A2_Title","PROJECT ALPHA LITE  v0.3.0",26,y,11); y+=24;
   Label("A2_Status","STATUS       : "+(DailyLossLocked?"LOCKED UNTIL MIDNIGHT":"RUNNING"),26,y); y+=18;
   Label("A2_Symbol","SYMBOL / TF  : "+_Symbol+" | "+EnumToString((ENUM_TIMEFRAMES)_Period),26,y); y+=20;

   Label("A2_Balance","BALANCE      : "+Money(balance)+" "+curr,26,y); y+=18;
   Label("A2_Equity","EQUITY       : "+Money(equity)+" "+curr+" (Start "+Money(DailyStartEquity)+")",26,y); y+=18;
   Label("A2_DayReal","DAILY REAL   : "+Money(dayReal)+" "+curr,26,y); y+=18;
   Label("A2_DayFloat","DAILY FLOAT  : "+Money(dayFloat)+" "+curr,26,y); y+=18;
   Label("A2_DayDD","DAILY DD     : "+DoubleToString(dayDD,2)+"% / "+DoubleToString(InpMaxDailyLossPercent,2)+"%",26,y); y+=18;
   Label("A2_OpenRisk","OPEN RISK    : "+Money(openRisk)+" ("+DoubleToString(openRiskPct,2)+"%)",26,y); y+=18;
   Label("A2_RemRisk","REM RISK CAP : "+Money(remRisk)+" ("+DoubleToString(remRiskPct,2)+"%)",26,y); y+=20;

   string regime=GetMarketRegime();
   string regimeTxt=regime;
   if(InpUseRegimeFilter && ArraySize(RegimeADX)>1)
      regimeTxt+=" (H4 ADX "+DoubleToString(RegimeADX[1],1)+")";
   Label("A2_Regime","REGIME       : "+regimeTxt,26,y); y+=18;
   Label("A2_Trend","H1 TREND     : "+tr,26,y); y+=18;
   Label("A2_RSI","RSI          : "+DoubleToString(ArraySize(RSI)>1?RSI[1]:0.0,2),26,y); y+=18;
   Label("A2_ADX","ADX          : "+((InpUseADXFilter||InpUseMomentumEntry)&&ArraySize(ADX)>1?DoubleToString(ADX[1],2):"OFF"),26,y); y+=18;
   Label("A2_ATR","ATR          : "+DoubleToString(CurrentATR(),DigitsValue()),26,y); y+=18;
   Label("A2_Spread","SPREAD       : "+IntegerToString((int)SpreadPoints())+" / "+IntegerToString((int)InpMaxSpreadPoints)+" pts",26,y); y+=18;
   Label("A2_Pos","POSITIONS    : "+IntegerToString(CountPositions())+" / "+IntegerToString(InpMaxOpenPositions),26,y); y+=18;
   Label("A2_Signal","SIGNAL       : "+sig,26,y); y+=20;

   Label("A2_Stats","PROTECTION & FILTERS",26,y,9); y+=18;
   Label("A2_Net","30D NET      : "+Money(SessionNet)+" | W "+IntegerToString(SessionWins)+" / L "+IntegerToString(SessionLosses),26,y); y+=18;
   Label("A2_Protect","PROTECTION   : "+protection+" | Streak "+IntegerToString(ConsecutiveLosses),26,y); y+=18;
   Label("A2_Exit","EXITS        : BE "+(InpUseBreakEven?"1R":"OFF")+" | TRL "+(InpUseTrailingStop?"1.5R":"OFF")+" | MAX "+IntegerToString(InpMaxTradeMinutes)+"m",26,y); y+=18;
   Label("A2_Session","SESSION      : "+sessTxt,26,y); y+=18;
   Label("A2_News","NEWS         : "+newsTxt,26,y); y+=18;
   Label("A2_Reject","LAST EVENT   : "+rejDisplay,26,y);

   ObjectSetInteger(0,"A2_Title",OBJPROP_COLOR,clrAqua);
   ObjectSetInteger(0,"A2_Status",OBJPROP_COLOR,DailyLossLocked?clrTomato:clrLime);
   ObjectSetInteger(0,"A2_DayReal",OBJPROP_COLOR,dayReal>=0.0?clrLime:clrTomato);
   ObjectSetInteger(0,"A2_DayFloat",OBJPROP_COLOR,dayFloat>=0.0?clrLime:clrTomato);
   ObjectSetInteger(0,"A2_DayDD",OBJPROP_COLOR,dayDD>=InpMaxDailyLossPercent*0.75?clrTomato:(dayDD>0.0?clrGold:clrLime));
   ObjectSetInteger(0,"A2_RemRisk",OBJPROP_COLOR,remRisk>0.0?clrLime:clrGold);
   ObjectSetInteger(0,"A2_Regime",OBJPROP_COLOR,regime=="BULL"?clrLime:(regime=="BEAR"?clrTomato:(regime=="VOL_SHOCK"?clrOrangeRed:clrGold)));
   ObjectSetInteger(0,"A2_Trend",OBJPROP_COLOR,tr=="BULLISH"?clrLime:(tr=="BEARISH"?clrTomato:clrSilver));
   ObjectSetInteger(0,"A2_Signal",OBJPROP_COLOR,b?clrLime:(s?clrTomato:clrSilver));
   ObjectSetInteger(0,"A2_Net",OBJPROP_COLOR,SessionNet>=0?clrLime:clrTomato);
   ObjectSetInteger(0,"A2_Protect",OBJPROP_COLOR,protOK?clrLime:clrTomato);
   ObjectSetInteger(0,"A2_Session",OBJPROP_COLOR,sessOK?clrLime:clrGold);
   ObjectSetInteger(0,"A2_News",OBJPROP_COLOR,newsOK?clrLime:clrTomato);
   ObjectSetInteger(0,"A2_Reject",OBJPROP_COLOR,StringFind(LastRejectionReason,"ACCEPTED")==0?clrLime:clrGold);

   ChartRedraw();
}

//------------------------- LIFECYCLE --------------------------------
int OnInit()
{
   ArraySetAsSeries(FastEMA,true);
   ArraySetAsSeries(SlowEMA,true);
   ArraySetAsSeries(RSI,true);
   ArraySetAsSeries(ADX,true);
   ArraySetAsSeries(ATR,true);
   ArraySetAsSeries(RegimeFastEMA,true);
   ArraySetAsSeries(RegimeSlowEMA,true);
   ArraySetAsSeries(RegimeADX,true);

   hFastEMA=iMA(_Symbol,_Period,InpFastEMAPeriod,0,MODE_EMA,PRICE_CLOSE);
   hSlowEMA=iMA(_Symbol,_Period,InpSlowEMAPeriod,0,MODE_EMA,PRICE_CLOSE);
   hRSI=iRSI(_Symbol,_Period,InpRSIPeriod,PRICE_CLOSE);
   hADX=iADX(_Symbol,_Period,InpADXPeriod);
   hATR=iATR(_Symbol,_Period,InpATRPeriod);

   if(InpUseRegimeFilter)
   {
      hRegimeFastEMA=iMA(_Symbol,InpRegimeTimeframe,InpRegimeFastEMA,0,MODE_EMA,PRICE_CLOSE);
      hRegimeSlowEMA=iMA(_Symbol,InpRegimeTimeframe,InpRegimeSlowEMA,0,MODE_EMA,PRICE_CLOSE);
      hRegimeADX    =iADX(_Symbol,InpRegimeTimeframe,InpRegimeADXPeriod);
   }

   if(hFastEMA==INVALID_HANDLE || hSlowEMA==INVALID_HANDLE ||
      hRSI==INVALID_HANDLE || hADX==INVALID_HANDLE || hATR==INVALID_HANDLE ||
      (InpUseRegimeFilter && (hRegimeFastEMA==INVALID_HANDLE ||
                              hRegimeSlowEMA==INVALID_HANDLE ||
                              hRegimeADX==INVALID_HANDLE)))
   {
      Print("[",EA_NAME,"] INITIALIZATION FAILED | indicator handle error=",GetLastError());
      return INIT_FAILED;
   }

   Trade.SetExpertMagicNumber(InpMagicNumber);
   Trade.SetTypeFillingBySymbol(_Symbol);

   TodayNetDirty=true;
   SyncDailyEquityReference();
   LoadTesterNewsCSV();
   ReadIndicators();
   RestoreOpenPositionMetas();

   datetime restoredTime=0; double restoredPrice=0.0;
   if(GetLatestOpenEntry(restoredTime,restoredPrice))
   {
      LastEntryTime=restoredTime;
      LastEntryPrice=restoredPrice;
   }
   datetime histEntryTime=GetLatestHistoryEntryTime();
   if(histEntryTime>LastEntryTime)
      LastEntryTime=histEntryTime;
   if(LastEntryTime>0)
   {
      int entryShift=iBarShift(_Symbol,_Period,LastEntryTime,false);
      if(entryShift==0)
         LastEntryBarTime=iTime(_Symbol,_Period,0);
   }

   UpdateConsecutiveLosses();
   UpdateStats();
   EventSetTimer(2);

   int serverOffsetHrs=(int)MathRound((double)(TimeCurrent()-TimeGMT())/3600.0);
   Print("[",EA_NAME,"] v0.3.0 loaded | ",_Symbol,
         " | ",EnumToString((ENUM_TIMEFRAMES)_Period),
         " | AcctCurr=",AccountInfoString(ACCOUNT_CURRENCY),
         " | ServerUTC=",serverOffsetHrs>=0?"+":"",serverOffsetHrs,"h",
         " | RiskSizing=",InpUseRiskSizing,
         " | InitRisk=",DoubleToString(InpRiskPercent,2),"%",
         " | MaxBasketRisk=",DoubleToString(InpMaxCombinedRiskPercent,2),"%",
         " | DailyDD=",DoubleToString(InpMaxDailyLossPercent,2),"%",
         " | StartEq=",Money(DailyStartEquity),
         " | Locked=",DailyLossLocked,
         " | Spacing=",InpMinMinutesBetweenTrades,"m",
         " | Session=",InpUseSessionFilter?(IntegerToString(InpSessionStartHour)+"-"+IntegerToString(InpSessionEndHour)):"OFF",
         " | News=",InpUseNewsFilter?(MQLInfoInteger(MQL_TESTER)?"TESTER_NO_HIST":"ON"):"OFF");

   Dashboard();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();

   if(hFastEMA!=INVALID_HANDLE) IndicatorRelease(hFastEMA);
   if(hSlowEMA!=INVALID_HANDLE) IndicatorRelease(hSlowEMA);
   if(hRSI!=INVALID_HANDLE) IndicatorRelease(hRSI);
   if(hADX!=INVALID_HANDLE) IndicatorRelease(hADX);
   if(hATR!=INVALID_HANDLE) IndicatorRelease(hATR);
   if(hRegimeFastEMA!=INVALID_HANDLE) IndicatorRelease(hRegimeFastEMA);
   if(hRegimeSlowEMA!=INVALID_HANDLE) IndicatorRelease(hRegimeSlowEMA);
   if(hRegimeADX!=INVALID_HANDLE) IndicatorRelease(hRegimeADX);

   DashboardDelete();
   ChartRedraw();
}

void OnTimer()
{
   if(InpShowDashboard && ReadIndicators())
      Dashboard();
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(trans.type==TRADE_TRANSACTION_DEAL_ADD)
   {
      TodayNetDirty=true;
      UpdateConsecutiveLosses();
   }
}

void OnTick()
{
   SyncDailyEquityReference();

   // Enforce the 3% daily loss limit (realized + floating + costs) every tick.
   // When triggered: lock trading until next server day and flatten all EA positions.
   if(InpUseDailyLossLimit && DailyStartEquity>0.0)
   {
      double dailyLimit=DailyStartEquity*(InpMaxDailyLossPercent/100.0);
      if(DailyLossLocked || TodayTotalNet()<=-dailyLimit)
      {
         if(!DailyLossLocked)
         {
            DailyLossLocked=true;
            PersistDailyProtectionState();
            RecordRejection("Daily 3% drawdown limit reached");
         }
         if(InpCloseOnDailyLimit && CountPositions()>0)
         {
            CloseType(POSITION_TYPE_BUY,"daily loss limit");
            CloseType(POSITION_TYPE_SELL,"daily loss limit");
         }
         CleanupClosedPositionMetas();
         return;
      }
   }

   if(!ReadIndicators()) return;

   // Management is allowed every tick, not just on a new bar.
   ManageTimeExit();
   ManageBreakEvenTrailing();
   CleanupClosedPositionMetas();

   if(!NewBar()) return;

   bool buy=false,sell=false;
   string trend="SIDEWAYS";
   GetSignals(buy,sell,trend);

   UpdateConsecutiveLosses();

   if(InpDebugMode)
   {
      Print("[",EA_NAME,"] New bar | Trend=",trend,
            " | RSI=",DoubleToString(RSI[1],2),
            " | ADX=",DoubleToString((InpUseADXFilter||InpUseMomentumEntry)?ADX[1]:0.0,2),
            " | ATR=",DoubleToString(CurrentATR(),DigitsValue()),
            " | Spread=",SpreadPoints(),
            " | Buy=",buy," | Sell=",sell,
            " | Positions=",CountPositions(),
            " | OpenRisk=",Money(CurrentOpenRiskMoney()),
            " | RemRisk=",Money(RemainingRiskMoney()));
   }

   // Opposite exits happen before new entries.
   if(buy || sell)
      ManageOpposite(buy,sell);

   if(!buy && !sell) return;

   // Protection, session, news, and execution filters run before new entries
   // (open trade management and opposite-signal exits still run 24/5).
   if(!ProtectionOK()) { RecordRejection("Daily/streak protection active"); return; }
   if(!SessionOK())    { RecordRejection("Outside trading session"); return; }
   if(!NewsOK())       { RecordRejection("News blackout: "+CachedNewsEvent); return; }
   if(!VolatilityOK()) { RecordRejection("ATR below minimum volatility"); return; }
   if(iTime(_Symbol,_Period,0)==LastEntryBarTime) { RecordRejection("Duplicate bar entry blocked"); return; }
   int open=CountPositions();
   if(open>=InpMaxOpenPositions) { RecordRejection("Max positions ("+IntegerToString(InpMaxOpenPositions)+") open"); return; }
   if(!SpacingOK())    { RecordRejection("Min entry spacing ("+IntegerToString(InpMinMinutesBetweenTrades)+"m)"); return; }
   if(!SpreadOK())     { RecordRejection("Spread "+IntegerToString((int)SpreadPoints())+" > "+IntegerToString((int)InpMaxSpreadPoints)); return; }

   string regReason="";
   if(buy)
   {
      if(!RegimeOK(true,regReason))
         RecordRejection("BUY "+regReason);
      else if(AddEntryAllowed(true))
         OpenBuy();
      else
         RecordRejection("BUY progressive entry blocked (ATR/BE)");
   }
   else if(sell)
   {
      if(!RegimeOK(false,regReason))
         RecordRejection("SELL "+regReason);
      else if(AddEntryAllowed(false))
         OpenSell();
      else
         RecordRejection("SELL progressive entry blocked (ATR/BE)");
   }
}
