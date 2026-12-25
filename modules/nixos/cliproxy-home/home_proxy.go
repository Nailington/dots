package main

import (
	"bufio"
	"bytes"
	"crypto/subtle"
	"encoding/base64"
	"flag"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"os"
	"regexp"
	"strings"
	"time"
)

var target = regexp.MustCompile(`^[A-Za-z0-9.-]+:443$`)

func allowed(addr string) bool {
	if !target.MatchString(addr) {
		return false
	}
	host := strings.ToLower(strings.TrimSuffix(addr, ":443"))
	if host == "platform.claude.com" {
		return true
	}
	for _, domain := range []string{"openai.com", "anthropic.com", "claude.ai", "chatgpt.com", "oaistatic.com"} {
		if host == domain || strings.HasSuffix(host, "."+domain) {
			return true
		}
	}
	return false
}

func authorized(header string, token []byte) bool {
	encoded, ok := strings.CutPrefix(header, "Basic ")
	if !ok {
		return false
	}
	decoded, err := base64.StdEncoding.DecodeString(encoded)
	user, _, _ := bytes.Cut(decoded, []byte(":"))
	return err == nil && subtle.ConstantTimeCompare(user, token) == 1
}

var tunnels = make(chan struct{}, 64)

func serve(c *net.TCPConn, token []byte) {
	defer c.Close()
	c.SetDeadline(time.Now().Add(10 * time.Second))
	reader := bufio.NewReader(io.LimitReader(c, 16<<10))
	req, err := http.ReadRequest(reader)
	if err != nil {
		return
	}
	reject := func(status string) {
		fmt.Fprintf(c, "HTTP/1.1 %s\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", status)
	}
	if req.Method != "CONNECT" {
		reject("405 Method Not Allowed")
		return
	}
	if !authorized(req.Header.Get("Proxy-Authorization"), token) {
		reject("407 Rejected")
		return
	}
	if !allowed(req.RequestURI) {
		reject("403 Rejected")
		return
	}
	select {
	case tunnels <- struct{}{}:
		defer func() { <-tunnels }()
	default:
		reject("503 Busy")
		return
	}
	dialer := net.Dialer{Timeout: 5 * time.Second, KeepAlive: 30 * time.Second}
	upstream, err := dialer.Dial("tcp", req.RequestURI)
	if err != nil {
		reject("502 Bad Gateway")
		return
	}
	defer upstream.Close()
	if _, err = io.WriteString(c, "HTTP/1.1 200 Connection Established\r\n\r\n"); err != nil {
		return
	}
	c.SetDeadline(time.Time{})
	// Preserve any TLS bytes read ahead with CONNECT, then copy directly between TCP sockets.
	go func() {
		defer upstream.Close()
		if n := reader.Buffered(); n > 0 {
			if _, err := io.CopyN(upstream, reader, int64(n)); err != nil {
				return
			}
		}
		io.Copy(upstream, c)
	}()
	io.Copy(c, upstream)
}

func main() {
	listen := flag.String("listen", "", "local IPv4")
	port := flag.Int("port", 8320, "TCP port")
	client := flag.String("allow-client", "", "authorized IPv4")
	file := flag.String("token-file", "", "token path")
	flag.Parse()
	ip, peer := net.ParseIP(*listen).To4(), net.ParseIP(*client).To4()
	if ip == nil || ip.IsUnspecified() || peer == nil || peer.IsUnspecified() {
		log.Fatal("invalid addresses")
	}
	token, err := os.ReadFile(*file)
	if err != nil {
		log.Fatal(err)
	}
	token = bytes.TrimSpace(token)
	if len(token) < 32 {
		log.Fatal("invalid token file")
	}
	l, err := net.ListenTCP("tcp4", &net.TCPAddr{IP: ip, Port: *port})
	if err != nil {
		log.Fatal(err)
	}
	slots := make(chan struct{}, 96)
	for {
		c, err := l.AcceptTCP()
		if err != nil {
			log.Fatal(err)
		}
		if !peer.Equal(c.RemoteAddr().(*net.TCPAddr).IP) {
			c.Close()
			continue
		}
		select {
		case slots <- struct{}{}:
			c.SetKeepAlivePeriod(30 * time.Second)
			go func() { defer func() { <-slots }(); serve(c, token) }()
		default:
			c.Close()
		}
	}
}
