package main

import (
	"context"
	"log"
	"net"
	"os"
	"os/signal"
	"sync"
	"syscall"
	"time"

	"github.com/google/uuid"
	"github.com/spiffe/go-spiffe/v2/spiffeid"
	"github.com/spiffe/go-spiffe/v2/spiffetls/tlsconfig"
	"github.com/spiffe/go-spiffe/v2/workloadapi"
	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials"
	"google.golang.org/grpc/peer"

	pb "github.com/example/database/proto"
)

const (
	// SPIRE Agent socket path (mounted via CSI driver or volume)
	socketPath = "unix:///run/spire/sockets/agent.sock"

	// gRPC server port
	grpcPort = ":50051"

	// Expected SPIFFE ID of the chat-agent (for authorization)
	chatAgentSpiffeID = "spiffe://example.org/chat-agent"
)

type Message struct {
	ID        string
	Message   string
	Timestamp int64
}

type DatabaseServer struct {
	pb.UnimplementedDatabaseServer
	messages   []Message
	messagesMu sync.RWMutex
	x509Source *workloadapi.X509Source
}

func main() {
	log.Println("Starting Database Service...")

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
	log.Printf("Database SPIFFE ID: %s", svid.ID)
	log.Printf("Certificate expires at: %s", svid.Certificates[0].NotAfter)

	// Create database server instance
	dbServer := &DatabaseServer{
		messages:   make([]Message, 0),
		x509Source: x509Source,
	}

	// Start gRPC server with mTLS
	if err := dbServer.startGRPCServer(ctx); err != nil {
		log.Fatalf("Failed to start gRPC server: %v", err)
	}
}

func (s *DatabaseServer) startGRPCServer(ctx context.Context) error {
	listener, err := net.Listen("tcp", grpcPort)
	if err != nil {
		return err
	}

	log.Printf("Starting gRPC server on %s with mTLS authentication", grpcPort)

	// Create allowed SPIFFE IDs for authorization
	chatAgentID, err := spiffeid.FromString(chatAgentSpiffeID)
	if err != nil {
		return err
	}

	// Create TLS config that requires and validates client certificates
	// Only accept connections from the chat-agent service
	tlsConfig := tlsconfig.MTLSServerConfig(
		s.x509Source,
		s.x509Source,
		tlsconfig.AuthorizeID(chatAgentID),
	)

	// Create gRPC server with mTLS
	grpcServer := grpc.NewServer(
		grpc.Creds(credentials.NewTLS(tlsConfig)),
	)

	// Register our service
	pb.RegisterDatabaseServer(grpcServer, s)

	// Start server in goroutine
	go func() {
		log.Println("Database service listening for mTLS connections...")
		if err := grpcServer.Serve(listener); err != nil {
			log.Fatalf("Failed to serve: %v", err)
		}
	}()

	// Monitor SVID updates
	go s.monitorSVIDUpdates(ctx)

	// Wait for shutdown signal
	sigChan := make(chan os.Signal, 1)
	signal.Notify(sigChan, syscall.SIGINT, syscall.SIGTERM)
	<-sigChan

	log.Println("Shutting down Database Service...")
	grpcServer.GracefulStop()

	return nil
}

func (s *DatabaseServer) monitorSVIDUpdates(ctx context.Context) {
	ticker := time.NewTicker(30 * time.Second)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			svid, err := s.x509Source.GetX509SVID()
			if err != nil {
				log.Printf("Error getting SVID: %v", err)
				continue
			}

			timeUntilExpiry := time.Until(svid.Certificates[0].NotAfter)
			log.Printf("SVID status - Expires in: %v", timeUntilExpiry)

			// SPIRE automatically rotates SVIDs at 50% of their lifetime
			// So for a 1-hour TTL, rotation happens at 30 minutes
			if timeUntilExpiry < 15*time.Minute {
				log.Printf("WARNING: SVID expiring soon! Time until expiry: %v", timeUntilExpiry)
			}
		}
	}
}

// StoreMessage implements the Database service StoreMessage RPC
func (s *DatabaseServer) StoreMessage(ctx context.Context, req *pb.StoreMessageRequest) (*pb.StoreMessageResponse, error) {
	// Get peer information for logging
	p, ok := peer.FromContext(ctx)
	if ok {
		log.Printf("Received StoreMessage request from: %v", p.Addr)
	}

	// Create new message with unique ID
	msg := Message{
		ID:        uuid.New().String(),
		Message:   req.Message,
		Timestamp: req.Timestamp,
	}

	// Store message
	s.messagesMu.Lock()
	s.messages = append(s.messages, msg)
	s.messagesMu.Unlock()

	log.Printf("Stored message: ID=%s, Message=%s, Timestamp=%d", msg.ID, msg.Message, msg.Timestamp)

	return &pb.StoreMessageResponse{
		MessageId: msg.ID,
		Success:   true,
	}, nil
}

// GetRecentMessages implements the Database service GetRecentMessages RPC
func (s *DatabaseServer) GetRecentMessages(ctx context.Context, req *pb.GetRecentMessagesRequest) (*pb.GetRecentMessagesResponse, error) {
	// Get peer information for logging
	p, ok := peer.FromContext(ctx)
	if ok {
		log.Printf("Received GetRecentMessages request from: %v", p.Addr)
	}

	s.messagesMu.RLock()
	defer s.messagesMu.RUnlock()

	// Calculate start index for recent messages
	limit := int(req.Limit)
	if limit <= 0 || limit > len(s.messages) {
		limit = len(s.messages)
	}

	startIdx := len(s.messages) - limit

	// Convert to protobuf messages
	pbMessages := make([]*pb.Message, 0, limit)
	for i := startIdx; i < len(s.messages); i++ {
		pbMessages = append(pbMessages, &pb.Message{
			Id:        s.messages[i].ID,
			Message:   s.messages[i].Message,
			Timestamp: s.messages[i].Timestamp,
		})
	}

	log.Printf("Returning %d recent messages", len(pbMessages))

	return &pb.GetRecentMessagesResponse{
		Messages: pbMessages,
	}, nil
}
