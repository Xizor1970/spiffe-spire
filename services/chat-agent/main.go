package main

import (
	"context"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/spiffe/go-spiffe/v2/spiffeid"
	"github.com/spiffe/go-spiffe/v2/spiffetls/tlsconfig"
	"github.com/spiffe/go-spiffe/v2/workloadapi"
	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials"

	pb "github.com/example/chat-agent/proto"
)

const (
	// SPIRE Agent socket path (mounted via CSI driver or volume)
	socketPath = "unix:///run/spire/sockets/agent.sock"

	// Database service address
	databaseAddr = "database:50051"

	// Expected SPIFFE ID of the database service
	databaseSpiffeID = "spiffe://example.org/database"

	// HTTP server port
	httpPort = ":8080"
)

type ChatMessage struct {
	Message   string    `json:"message"`
	Timestamp time.Time `json:"timestamp"`
}

type ChatAgent struct {
	x509Source *workloadapi.X509Source
	dbClient   pb.DatabaseClient
	dbConn     *grpc.ClientConn
}

func main() {
	log.Println("Starting Chat Agent Service...")

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	// Create X.509 source from SPIRE Workload API
	log.Println("Connecting to SPIRE Workload API at", socketPath)
	x509Source, err := workloadapi.NewX509Source(
		ctx,
		workloadapi.WithClientOptions(workloadapi.WithAddr(socketPath)),
	)
	if err != nil {
		log.Fatalf("Unable to create X509Source: %v", err)
	}
	defer x509Source.Close()

	// Log our SPIFFE ID
	svid, err := x509Source.GetX509SVID()
	if err != nil {
		log.Fatalf("Unable to get X509 SVID: %v", err)
	}
	log.Printf("Chat Agent SPIFFE ID: %s", svid.ID)

	// Create chat agent instance
	agent := &ChatAgent{
		x509Source: x509Source,
	}

	// Connect to database service with mTLS
	if err := agent.connectToDatabase(ctx); err != nil {
		log.Fatalf("Failed to connect to database: %v", err)
	}
	defer agent.dbConn.Close()

	// Start HTTP server
	go agent.startHTTPServer()

	// Wait for shutdown signal
	sigChan := make(chan os.Signal, 1)
	signal.Notify(sigChan, syscall.SIGINT, syscall.SIGTERM)
	<-sigChan

	log.Println("Shutting down Chat Agent Service...")
}

func (a *ChatAgent) connectToDatabase(ctx context.Context) error {
	log.Printf("Connecting to database at %s with mTLS...", databaseAddr)

	// Create expected SPIFFE ID for database
	dbID, err := spiffeid.FromString(databaseSpiffeID)
	if err != nil {
		return fmt.Errorf("invalid database SPIFFE ID: %v", err)
	}

	// Create TLS config that validates the database's SPIFFE ID
	tlsConfig := tlsconfig.MTLSClientConfig(a.x509Source, a.x509Source, tlsconfig.AuthorizeID(dbID))

	// Create gRPC connection with mTLS
	conn, err := grpc.Dial(
		databaseAddr,
		grpc.WithTransportCredentials(credentials.NewTLS(tlsConfig)),
	)
	if err != nil {
		return fmt.Errorf("failed to dial database: %v", err)
	}

	a.dbConn = conn
	a.dbClient = pb.NewDatabaseClient(conn)

	log.Println("Successfully connected to database with mTLS authentication")
	return nil
}

func (a *ChatAgent) startHTTPServer() {
	mux := http.NewServeMux()

	// Health check endpoint
	mux.HandleFunc("/health", func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
		json.NewEncoder(w).Encode(map[string]string{
			"status": "healthy",
			"service": "chat-agent",
		})
	})

	// Chat endpoint
	mux.HandleFunc("/chat", a.handleChat)

	// SPIFFE ID endpoint (for debugging)
	mux.HandleFunc("/spiffe-id", func(w http.ResponseWriter, r *http.Request) {
		svid, err := a.x509Source.GetX509SVID()
		if err != nil {
			http.Error(w, "Failed to get SVID", http.StatusInternalServerError)
			return
		}

		json.NewEncoder(w).Encode(map[string]interface{}{
			"spiffe_id": svid.ID.String(),
			"expires_at": svid.Certificates[0].NotAfter,
		})
	})

	log.Printf("Starting HTTP server on %s", httpPort)
	if err := http.ListenAndServe(httpPort, mux); err != nil {
		log.Fatalf("HTTP server failed: %v", err)
	}
}

func (a *ChatAgent) handleChat(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	var msg ChatMessage
	if err := json.NewDecoder(r.Body).Decode(&msg); err != nil {
		http.Error(w, "Invalid request body", http.StatusBadRequest)
		return
	}

	msg.Timestamp = time.Now()

	// Store message in database via mTLS-authenticated gRPC call
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	req := &pb.StoreMessageRequest{
		Message:   msg.Message,
		Timestamp: msg.Timestamp.Unix(),
	}

	resp, err := a.dbClient.StoreMessage(ctx, req)
	if err != nil {
		log.Printf("Failed to store message: %v", err)
		http.Error(w, "Failed to store message", http.StatusInternalServerError)
		return
	}

	log.Printf("Message stored with ID: %s", resp.MessageId)

	// Return response
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(map[string]interface{}{
		"message_id": resp.MessageId,
		"message":    msg.Message,
		"timestamp":  msg.Timestamp,
		"stored":     true,
	})
}
