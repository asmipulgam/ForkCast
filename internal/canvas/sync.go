package canvas

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/asmipulgam/ForkCast/internal/store"
)

// Syncer copies assignments from Canvas into the deadlines table.
type Syncer struct {
	DB     *pgxpool.Pool
	Box    *Box
	Client *http.Client
}

// Connect tries the link, then saves it with its deadlines. When Canvas is only
// having trouble, it saves the link and leaves the rest to the next sync.
func (s *Syncer) Connect(ctx context.Context, userID, link string) (u store.User, err error) {
	found, problem := download(ctx, s.Client, link)
	if errors.Is(problem, ErrRefused) {
		return u, ErrRefused
	}
	err = pgx.BeginFunc(ctx, s.DB, func(tx pgx.Tx) error {
		q := store.New(tx)
		u, err = q.SetCanvasFeed(ctx, store.SetCanvasFeedParams{
			ID: userID, CanvasFeed: s.Box.Seal(userID, link), Synced: problem == nil,
		})
		if err != nil || problem != nil {
			return err
		}
		return save(ctx, q, userID, found)
	})
	return u, err
}

// Disconnect forgets the link and everything that came from it.
func (s *Syncer) Disconnect(ctx context.Context, userID string) (u store.User, err error) {
	err = pgx.BeginFunc(ctx, s.DB, func(tx pgx.Tx) error {
		q := store.New(tx)
		if u, err = q.SetCanvasFeed(ctx, store.SetCanvasFeedParams{ID: userID}); err != nil {
			return err
		}
		return q.DeleteDeadlines(ctx, userID)
	})
	return u, err
}

// Run checks every minute for students whose last sync is over an hour old. It
// returns when ctx ends.
func (s *Syncer) Run(ctx context.Context) {
	tick := time.NewTicker(time.Minute)
	defer tick.Stop()
	for {
		s.SyncDue(ctx)
		select {
		case <-ctx.Done():
			return
		case <-tick.C:
		}
	}
}

// SyncDue syncs everyone who is due. One student's problem doesn't stop the rest.
func (s *Syncer) SyncDue(ctx context.Context) {
	for ctx.Err() == nil {
		c, err := store.New(s.DB).ClaimCanvasSync(ctx)
		if errors.Is(err, pgx.ErrNoRows) {
			return
		}
		if err != nil {
			slog.Error("canvas sync stopped early", "err", err)
			return
		}
		if err := s.syncOne(ctx, c.ID, c.CanvasFeed); err != nil {
			slog.Warn("canvas sync failed", "user", c.ID, "err", err)
		}
	}
}

func (s *Syncer) syncOne(ctx context.Context, userID string, sealed []byte) error {
	link, err := s.Box.Open(userID, sealed)
	if err != nil {
		return err
	}
	found, err := download(ctx, s.Client, link)
	if errors.Is(err, ErrRefused) {
		return errors.Join(err, store.New(s.DB).CanvasRefused(ctx, store.CanvasRefusedParams{ID: userID, CanvasFeed: sealed}))
	}
	if err != nil {
		return err
	}
	return pgx.BeginFunc(ctx, s.DB, func(tx pgx.Tx) error {
		q := store.New(tx)
		n, err := q.CanvasAccepted(ctx, store.CanvasAcceptedParams{ID: userID, CanvasFeed: sealed})
		if err != nil || n == 0 {
			return err
		}
		return save(ctx, q, userID, found)
	})
}

func save(ctx context.Context, q *store.Queries, userID string, found []assignment) error {
	// Not nil: a nil slice would reach SQL as NULL.
	p := store.UpsertDeadlinesParams{UserID: userID, Uids: []string{}}
	for _, a := range found {
		p.Uids = append(p.Uids, a.uid)
		p.Courses = append(p.Courses, a.course)
		p.Titles = append(p.Titles, a.title)
		p.Dues = append(p.Dues, a.due)
	}
	if err := q.UpsertDeadlines(ctx, p); err != nil {
		return err
	}
	return q.RemoveMissingDeadlines(ctx, store.RemoveMissingDeadlinesParams{UserID: userID, Uids: p.Uids})
}
