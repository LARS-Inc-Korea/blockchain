package main

import (
	"encoding/json"
	"fmt"
	"log"
	"time"

	"github.com/hyperledger/fabric-contract-api-go/contractapi"
)

// EmotionRecord represents a user's emotion analysis record
type EmotionRecord struct {
	RecordID      string    `json:"recordId"`
	UserID        string    `json:"userId"`
	Timestamp     int64     `json:"timestamp"`
	EmotionHash   string    `json:"emotionHash"`
	Confidence    float64   `json:"confidence"`
	Source        string    `json:"source"` // "text", "voice", "face"
	Service       string    `json:"service"` // "aivora"
	Verified      bool      `json:"verified"`
	VerifierID    string    `json:"verifierId,omitempty"`
	VerifiedTime  int64     `json:"verifiedTime,omitempty"`
}

// RecommendationRecord represents a recommendation with user feedback
type RecommendationRecord struct {
	RecordID          string    `json:"recordId"`
	UserID            string    `json:"userId"`
	ItemID            string    `json:"itemId"`
	ItemType          string    `json:"itemType"` // "movie", "travel", "wrap"
	RecommendedAt     int64     `json:"recommendedAt"`
	FactorString      string    `json:"factorString"` // JSON string of factors
	UserChoice        string    `json:"userChoice"` // "selected", "skipped", "rejected"
	FeedbackScore     int       `json:"feedbackScore"` // 1-5
	FeedbackTime      int64     `json:"feedbackTime,omitempty"`
	Service           string    `json:"service"` // "luminaic", "rekora"
}

// VehicleRecord represents a vehicle wrap installation record
type VehicleRecord struct {
	RecordID          string    `json:"recordId"`
	VIN               string    `json:"vin"`
	FilmSpecHash      string    `json:"filmSpecHash"`
	InstallerID       string    `json:"installerId"`
	InstalledAt       int64     `json:"installedAt"`
	Cost              string    `json:"cost"`
	QualityScore      int       `json:"qualityScore"` // 1-100
	PhotoHashList     []string  `json:"photoHashList"`
	Service           string    `json:"service"` // "rekora"
}

// DataMarketplaceItem represents a tradeable data asset
type DataMarketplaceItem struct {
	ItemID            string    `json:"itemId"`
	OwnerUserID       string    `json:"ownerUserId"`
	DataType          string    `json:"dataType"` // "emotion", "preference", "behavior"
	DataHash          string    `json:"dataHash"`
	CreatedAt         int64     `json:"createdAt"`
	Price             string    `json:"price"` // in USD cents
	Available         bool      `json:"available"`
	BuyerID           string    `json:"buyerId,omitempty"`
	TransactionHash   string    `json:"transactionHash,omitempty"`
	TransactionTime   int64     `json:"transactionTime,omitempty"`
}

// LARSChaincode implements the Fabric smart contract
type LARSChaincode struct {
	contractapi.Contract
}

// InitLedger initializes the chaincode
func (lc *LARSChaincode) InitLedger(ctx contractapi.TransactionContextInterface) error {
	log.Println("LARS Blockchain Network initialized")
	return nil
}

// === EMOTION RECORDS ===

// RecordEmotion records an emotion analysis result
func (lc *LARSChaincode) RecordEmotion(
	ctx contractapi.TransactionContextInterface,
	recordID, userID, emotionHash, source string,
	confidence float64,
) error {
	if recordID == "" || userID == "" || emotionHash == "" {
		return fmt.Errorf("recordID, userID, and emotionHash are required")
	}

	emotion := EmotionRecord{
		RecordID:    recordID,
		UserID:      userID,
		Timestamp:   time.Now().Unix(),
		EmotionHash: emotionHash,
		Confidence:  confidence,
		Source:      source,
		Service:     "aivora",
		Verified:    false,
	}

	emotionJSON, err := json.Marshal(emotion)
	if err != nil {
		return fmt.Errorf("failed to marshal emotion: %v", err)
	}

	return ctx.GetStub().PutState(fmt.Sprintf("emotion-%s-%s", userID, recordID), emotionJSON)
}

// GetEmotionHistory retrieves all emotion records for a user
func (lc *LARSChaincode) GetEmotionHistory(
	ctx contractapi.TransactionContextInterface,
	userID string,
) ([]*EmotionRecord, error) {
	if userID == "" {
		return nil, fmt.Errorf("userID is required")
	}

	queryString := fmt.Sprintf(`{"selector":{"userId":"%s","docType":"emotion"}}`, userID)
	resultsIterator, err := ctx.GetStub().GetQueryResultsForQueryString(queryString)
	if err != nil {
		return nil, fmt.Errorf("query failed: %v", err)
	}
	defer resultsIterator.Close()

	var emotions []*EmotionRecord
	for resultsIterator.HasNext() {
		queryResponse, err := resultsIterator.Next()
		if err != nil {
			return nil, err
		}

		var emotion EmotionRecord
		if err := json.Unmarshal(queryResponse.Value, &emotion); err != nil {
			return nil, err
		}
		emotions = append(emotions, &emotion)
	}

	return emotions, nil
}

// VerifyEmotion marks an emotion record as verified
func (lc *LARSChaincode) VerifyEmotion(
	ctx contractapi.TransactionContextInterface,
	recordID, userID, verifierID string,
) error {
	emotionKey := fmt.Sprintf("emotion-%s-%s", userID, recordID)
	emotionJSON, err := ctx.GetStub().GetState(emotionKey)
	if err != nil {
		return fmt.Errorf("failed to read emotion: %v", err)
	}
	if emotionJSON == nil {
		return fmt.Errorf("emotion not found")
	}

	var emotion EmotionRecord
	if err := json.Unmarshal(emotionJSON, &emotion); err != nil {
		return fmt.Errorf("failed to unmarshal emotion: %v", err)
	}

	emotion.Verified = true
	emotion.VerifierID = verifierID
	emotion.VerifiedTime = time.Now().Unix()

	updatedJSON, err := json.Marshal(emotion)
	if err != nil {
		return fmt.Errorf("failed to marshal emotion: %v", err)
	}

	return ctx.GetStub().PutState(emotionKey, updatedJSON)
}

// === RECOMMENDATION RECORDS ===

// RecordRecommendation records a recommendation
func (lc *LARSChaincode) RecordRecommendation(
	ctx contractapi.TransactionContextInterface,
	recordID, userID, itemID, itemType, factorString string,
) error {
	if recordID == "" || userID == "" || itemID == "" {
		return fmt.Errorf("recordID, userID, and itemID are required")
	}

	rec := RecommendationRecord{
		RecordID:     recordID,
		UserID:       userID,
		ItemID:       itemID,
		ItemType:     itemType,
		RecommendedAt: time.Now().Unix(),
		FactorString: factorString,
		UserChoice:   "pending",
		Service:      "luminaic",
	}

	recJSON, err := json.Marshal(rec)
	if err != nil {
		return fmt.Errorf("failed to marshal recommendation: %v", err)
	}

	return ctx.GetStub().PutState(fmt.Sprintf("rec-%s-%s", userID, recordID), recJSON)
}

// RecordUserFeedback records user's choice on a recommendation
func (lc *LARSChaincode) RecordUserFeedback(
	ctx contractapi.TransactionContextInterface,
	recordID, userID, choice string,
	feedbackScore int,
) error {
	recKey := fmt.Sprintf("rec-%s-%s", userID, recordID)
	recJSON, err := ctx.GetStub().GetState(recKey)
	if err != nil {
		return fmt.Errorf("failed to read recommendation: %v", err)
	}
	if recJSON == nil {
		return fmt.Errorf("recommendation not found")
	}

	var rec RecommendationRecord
	if err := json.Unmarshal(recJSON, &rec); err != nil {
		return fmt.Errorf("failed to unmarshal recommendation: %v", err)
	}

	rec.UserChoice = choice
	rec.FeedbackScore = feedbackScore
	rec.FeedbackTime = time.Now().Unix()

	updatedJSON, err := json.Marshal(rec)
	if err != nil {
		return fmt.Errorf("failed to marshal recommendation: %v", err)
	}

	return ctx.GetStub().PutState(recKey, updatedJSON)
}

// GetRecommendationHistory retrieves all recommendations for a user
func (lc *LARSChaincode) GetRecommendationHistory(
	ctx contractapi.TransactionContextInterface,
	userID string,
) ([]*RecommendationRecord, error) {
	if userID == "" {
		return nil, fmt.Errorf("userID is required")
	}

	queryString := fmt.Sprintf(`{"selector":{"userId":"%s","docType":"recommendation"}}`, userID)
	resultsIterator, err := ctx.GetStub().GetQueryResultsForQueryString(queryString)
	if err != nil {
		return nil, fmt.Errorf("query failed: %v", err)
	}
	defer resultsIterator.Close()

	var recs []*RecommendationRecord
	for resultsIterator.HasNext() {
		queryResponse, err := resultsIterator.Next()
		if err != nil {
			return nil, err
		}

		var rec RecommendationRecord
		if err := json.Unmarshal(queryResponse.Value, &rec); err != nil {
			return nil, err
		}
		recs = append(recs, &rec)
	}

	return recs, nil
}

// === VEHICLE RECORDS ===

// RecordVehicleInstallation records a vehicle wrap installation
func (lc *LARSChaincode) RecordVehicleInstallation(
	ctx contractapi.TransactionContextInterface,
	recordID, vin, filmSpecHash, installerID, cost string,
	photoHashes []string,
) error {
	if recordID == "" || vin == "" || installerID == "" {
		return fmt.Errorf("recordID, vin, and installerID are required")
	}

	vehicle := VehicleRecord{
		RecordID:      recordID,
		VIN:           vin,
		FilmSpecHash:  filmSpecHash,
		InstallerID:   installerID,
		InstalledAt:   time.Now().Unix(),
		Cost:          cost,
		QualityScore:  0,
		PhotoHashList: photoHashes,
		Service:       "rekora",
	}

	vehicleJSON, err := json.Marshal(vehicle)
	if err != nil {
		return fmt.Errorf("failed to marshal vehicle: %v", err)
	}

	return ctx.GetStub().PutState(fmt.Sprintf("vehicle-%s", vin), vehicleJSON)
}

// GetVehicleHistory retrieves installation history for a vehicle
func (lc *LARSChaincode) GetVehicleHistory(
	ctx contractapi.TransactionContextInterface,
	vin string,
) ([]*VehicleRecord, error) {
	if vin == "" {
		return nil, fmt.Errorf("vin is required")
	}

	historyIterator, err := ctx.GetStub().GetHistoryForKey(fmt.Sprintf("vehicle-%s", vin))
	if err != nil {
		return nil, fmt.Errorf("failed to read history: %v", err)
	}
	defer historyIterator.Close()

	var vehicles []*VehicleRecord
	for historyIterator.HasNext() {
		historyData, err := historyIterator.Next()
		if err != nil {
			return nil, err
		}

		var vehicle VehicleRecord
		if err := json.Unmarshal(historyData.Value, &vehicle); err != nil {
			return nil, err
		}
		vehicles = append(vehicles, &vehicle)
	}

	return vehicles, nil
}

// === DATA MARKETPLACE ===

// ListDataForSale creates a data marketplace listing
func (lc *LARSChaincode) ListDataForSale(
	ctx contractapi.TransactionContextInterface,
	itemID, ownerID, dataType, dataHash, price string,
) error {
	if itemID == "" || ownerID == "" || dataHash == "" {
		return fmt.Errorf("itemID, ownerID, and dataHash are required")
	}

	item := DataMarketplaceItem{
		ItemID:      itemID,
		OwnerUserID: ownerID,
		DataType:    dataType,
		DataHash:    dataHash,
		CreatedAt:   time.Now().Unix(),
		Price:       price,
		Available:   true,
	}

	itemJSON, err := json.Marshal(item)
	if err != nil {
		return fmt.Errorf("failed to marshal item: %v", err)
	}

	return ctx.GetStub().PutState(fmt.Sprintf("marketplace-%s", itemID), itemJSON)
}

// BuyData completes a data marketplace transaction
func (lc *LARSChaincode) BuyData(
	ctx contractapi.TransactionContextInterface,
	itemID, buyerID, transactionHash string,
) error {
	itemKey := fmt.Sprintf("marketplace-%s", itemID)
	itemJSON, err := ctx.GetStub().GetState(itemKey)
	if err != nil {
		return fmt.Errorf("failed to read item: %v", err)
	}
	if itemJSON == nil {
		return fmt.Errorf("item not found")
	}

	var item DataMarketplaceItem
	if err := json.Unmarshal(itemJSON, &item); err != nil {
		return fmt.Errorf("failed to unmarshal item: %v", err)
	}

	if !item.Available {
		return fmt.Errorf("item is not available")
	}

	item.Available = false
	item.BuyerID = buyerID
	item.TransactionHash = transactionHash
	item.TransactionTime = time.Now().Unix()

	updatedJSON, err := json.Marshal(item)
	if err != nil {
		return fmt.Errorf("failed to marshal item: %v", err)
	}

	return ctx.GetStub().PutState(itemKey, updatedJSON)
}

// GetMarketplaceListings retrieves all available data items
func (lc *LARSChaincode) GetMarketplaceListings(
	ctx contractapi.TransactionContextInterface,
) ([]*DataMarketplaceItem, error) {
	queryString := `{"selector":{"available":true}}`
	resultsIterator, err := ctx.GetStub().GetQueryResultsForQueryString(queryString)
	if err != nil {
		return nil, fmt.Errorf("query failed: %v", err)
	}
	defer resultsIterator.Close()

	var items []*DataMarketplaceItem
	for resultsIterator.HasNext() {
		queryResponse, err := resultsIterator.Next()
		if err != nil {
			return nil, err
		}

		var item DataMarketplaceItem
		if err := json.Unmarshal(queryResponse.Value, &item); err != nil {
			return nil, err
		}
		items = append(items, &item)
	}

	return items, nil
}

// === HELPER FUNCTIONS ===

// GetRecordByID retrieves any record by its key
func (lc *LARSChaincode) GetRecordByID(
	ctx contractapi.TransactionContextInterface,
	recordKey string,
) (string, error) {
	recordJSON, err := ctx.GetStub().GetState(recordKey)
	if err != nil {
		return "", fmt.Errorf("failed to read state: %v", err)
	}
	if recordJSON == nil {
		return "", fmt.Errorf("record not found")
	}

	return string(recordJSON), nil
}

func main() {
	chaincode, err := contractapi.NewChaincode(&LARSChaincode{})
	if err != nil {
		log.Panicf("Error creating chaincode: %v", err)
	}

	if err := chaincode.Start(); err != nil {
		log.Panicf("Error starting chaincode: %v", err)
	}
}
